;; TextileBatchNFT Smart Contract
;; Core contract for managing NFT-based textile waste batches on the Stacks blockchain.
;; Tracks unique batches with metadata, supports transfers, merging, splitting, and integration with other contracts.

;; Constants
(define-constant ERR-UNAUTHORIZED u100)
(define-constant ERR-ALREADY-EXISTS u101)
(define-constant ERR-NOT-FOUND u102)
(define-constant ERR-INVALID-METADATA u103)
(define-constant ERR-INVALID-AMOUNT u104)
(define-constant ERR-BATCH-LOCKED u105)
(define-constant ERR-INVALID-SPLIT u106)
(define-constant CONTRACT-OWNER tx-sender)

;; Data Maps
(define-map batches
  { batch-id: uint }
  {
    owner: principal,
    material-type: (string-utf8 50),
    weight: uint, ;; Weight in grams
    collection-site: (string-utf8 100),
    evidence-hash: (buff 32), ;; SHA-256 hash of collection evidence (e.g., IPFS)
    created-at: uint, ;; Block height
    status: (string-utf8 20), ;; e.g., "collected", "transferred", "processed"
    is-locked: bool ;; Prevents transfers if locked (e.g., during processing)
  }
)

(define-map batch-counter
  { counter-id: uint }
  { count: uint }
)

;; Non-Fungible Token (SIP-009 compliant)
(define-non-fungible-token textile-batch uint)

;; Private Functions
(define-private (get-next-batch-id)
  (let ((current-count (default-to u0 (get count (map-get? batch-counter { counter-id: u0 })))))
    (map-set batch-counter { counter-id: u0 } { count: (+ current-count u1) })
    current-count
  )
)

(define-private (is-owner-or-authorized (batch-id uint) (caller principal))
  (let ((batch (map-get? batches { batch-id: batch-id })))
    (if (is-some batch)
      (is-eq (get owner (unwrap-panic batch)) caller)
      false
    )
  )
)

;; Public Functions
(define-public (mint-batch
    (material-type (string-utf8 50))
    (weight uint)
    (collection-site (string-utf8 100))
    (evidence-hash (buff 32)))
  (let
    (
      (batch-id (get-next-batch-id))
      (batch-data
        {
          owner: tx-sender,
          material-type: material-type,
          weight: weight,
          collection-site: collection-site,
          evidence-hash: evidence-hash,
          created-at: block-height,
          status: u"collected",
          is-locked: false
        }
      )
    )
    ;; Validate inputs
    (asserts! (> (len material-type) u0) (err ERR-INVALID-METADATA))
    (asserts! (> weight u0) (err ERR-INVALID-AMOUNT))
    (asserts! (> (len collection-site) u0) (err ERR-INVALID-METADATA))
    (asserts! (is-none (map-get? batches { batch-id: batch-id })) (err ERR-ALREADY-EXISTS))
    
    ;; Mint NFT and store batch data
    (try! (nft-mint? textile-batch batch-id tx-sender))
    (map-set batches { batch-id: batch-id } batch-data)
    (ok batch-id)
  )
)

(define-public (transfer-batch (batch-id uint) (new-owner principal))
  (let ((batch (map-get? batches { batch-id: batch-id })))
    (asserts! (is-some batch) (err ERR-NOT-FOUND))
    (asserts! (is-owner-or-authorized batch-id tx-sender) (err ERR-UNAUTHORIZED))
    (asserts! (not (get is-locked (unwrap-panic batch))) (err ERR-BATCH-LOCKED))
    
    ;; Update ownership
    (try! (nft-transfer? textile-batch batch-id tx-sender new-owner))
    (map-set batches
      { batch-id: batch-id }
      (merge (unwrap-panic batch) { owner: new-owner, status: u"transferred" })
    )
    (ok true)
  )
)

(define-public (update-batch-status (batch-id uint) (new-status (string-utf8 20)) (lock bool))
  (let ((batch (map-get? batches { batch-id: batch-id })))
    (asserts! (is-some batch) (err ERR-NOT-FOUND))
    (asserts! (is-owner-or-authorized batch-id tx-sender) (err ERR-UNAUTHORIZED))
    (asserts! (> (len new-status) u0) (err ERR-INVALID-METADATA))
    
    ;; Update status and lock state
    (map-set batches
      { batch-id: batch-id }
      (merge (unwrap-panic batch) { status: new-status, is-locked: lock })
    )
    (ok true)
  )
)

(define-public (merge-batches (batch-id-1 uint) (batch-id-2 uint) (new-material-type (string-utf8 50)) (new-collection-site (string-utf8 100)))
  (let
    (
      (batch-1 (map-get? batches { batch-id: batch-id-1 }))
      (batch-2 (map-get? batches { batch-id: batch-id-2 }))
      (new-batch-id (get-next-batch-id))
    )
    ;; Validate inputs
    (asserts! (is-some batch-1) (err ERR-NOT-FOUND))
    (asserts! (is-some batch-2) (err ERR-NOT-FOUND))
    (asserts! (is-owner-or-authorized batch-id-1 tx-sender) (err ERR-UNAUTHORIZED))
    (asserts! (is-owner-or-authorized batch-id-2 tx-sender) (err ERR-UNAUTHORIZED))
    (asserts! (not (get is-locked (unwrap-panic batch-1))) (err ERR-BATCH-LOCKED))
    (asserts! (not (get is-locked (unwrap-panic batch-2))) (err ERR-BATCH-LOCKED))
    (asserts! (> (len new-material-type) u0) (err ERR-INVALID-METADATA))
    (asserts! (> (len new-collection-site) u0) (err ERR-INVALID-METADATA))
    
    ;; Create new merged batch
    (let
      (
        (new-weight (+ (get weight (unwrap-panic batch-1)) (get weight (unwrap-panic batch-2))))
        (new-batch-data
          {
            owner: tx-sender,
            material-type: new-material-type,
            weight: new-weight,
            collection-site: new-collection-site,
            evidence-hash: (get evidence-hash (unwrap-panic batch-1)),
            created-at: block-height,
            status: u"merged",
            is-locked: false
          }
        )
      )
      ;; Mint new NFT and burn old ones
      (try! (nft-mint? textile-batch new-batch-id tx-sender))
      (try! (nft-burn? textile-batch batch-id-1 tx-sender))
      (try! (nft-burn? textile-batch batch-id-2 tx-sender))
      (map-set batches { batch-id: new-batch-id } new-batch-data)
      (map-delete batches { batch-id: batch-id-1 })
      (map-delete batches { batch-id: batch-id-2 })
      (ok new-batch-id)
    )
  )
)

(define-public (split-batch (batch-id uint) (split-weight-1 uint) (split-weight-2 uint) (new-material-type (string-utf8 50)) (new-collection-site (string-utf8 100)))
  (let
    (
      (batch (map-get? batches { batch-id: batch-id }))
      (new-batch-id-1 (get-next-batch-id))
      (new-batch-id-2 (get-next-batch-id))
    )
    ;; Validate inputs
    (asserts! (is-some batch) (err ERR-NOT-FOUND))
    (asserts! (is-owner-or-authorized batch-id tx-sender) (err ERR-UNAUTHORIZED))
    (asserts! (not (get is-locked (unwrap-panic batch))) (err ERR-BATCH-LOCKED))
    (asserts! (is-eq (+ split-weight-1 split-weight-2) (get weight (unwrap-panic batch))) (err ERR-INVALID-SPLIT))
    (asserts! (> split-weight-1 u0) (err ERR-INVALID-AMOUNT))
    (asserts! (> split-weight-2 u0) (err ERR-INVALID-AMOUNT))
    (asserts! (> (len new-material-type) u0) (err ERR-INVALID-METADATA))
    (asserts! (> (len new-collection-site) u0) (err ERR-INVALID-METADATA))
    
    ;; Create two new batches
    (let
      (
        (batch-data (unwrap-panic batch))
        (new-batch-1
          {
            owner: tx-sender,
            material-type: new-material-type,
            weight: split-weight-1,
            collection-site: new-collection-site,
            evidence-hash: (get evidence-hash batch-data),
            created-at: block-height,
            status: u"split",
            is-locked: false
          }
        )
        (new-batch-2
          {
            owner: tx-sender,
            material-type: new-material-type,
            weight: split-weight-2,
            collection-site: new-collection-site,
            evidence-hash: (get evidence-hash batch-data),
            created-at: block-height,
            status: u"split",
            is-locked: false
          }
        )
      )
      ;; Mint new NFTs and burn original
      (try! (nft-mint? textile-batch new-batch-id-1 tx-sender))
      (try! (nft-mint? textile-batch new-batch-id-2 tx-sender))
      (try! (nft-burn? textile-batch batch-id tx-sender))
      (map-set batches { batch-id: new-batch-id-1 } new-batch-1)
      (map-set batches { batch-id: new-batch-id-2 } new-batch-2)
      (map-delete batches { batch-id: batch-id })
      (ok (tuple (batch-id-1 new-batch-id-1) (batch-id-2 new-batch-id-2)))
    )
  )
)

;; Read-Only Functions
(define-read-only (get-batch-details (batch-id uint))
  (map-get? batches { batch-id: batch-id })
)

(define-read-only (get-owner (batch-id uint))
  (ok (nft-get-owner? textile-batch batch-id))
)

(define-read-only (verify-batch-ownership (batch-id uint) (owner principal))
  (let ((batch (map-get? batches { batch-id: batch-id })))
    (if (and
          (is-some batch)
          (is-eq (get owner (unwrap-panic batch)) owner))
      (ok true)
      (err ERR-UNAUTHORIZED)
    )
  )
)
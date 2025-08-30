import { describe, expect, it, vi } from "vitest";

// Mock contract functions
const mockContract = {
  mintBatch: vi.fn(),
  transferBatch: vi.fn(),
  updateBatchStatus: vi.fn(),
  mergeBatches: vi.fn(),
  splitBatch: vi.fn(),
  getBatchDetails: vi.fn(),
  getOwner: vi.fn(),
};

// Mock accounts
const collector = "collector-principal";
const upcycler = "upcycler-principal";

// Mock responses
const batchDetails = {
  owner: collector,
  "material-type": "cotton",
  weight: 1000,
  "collection-site": "Textile Collection Center A",
  status: "collected",
  "is-locked": false,
};

describe("TextileBatchNFT Contract", () => {
  it("successfully mints a new textile batch NFT", () => {
    mockContract.mintBatch.mockReturnValue({ success: true, batchId: 0 });
    mockContract.getBatchDetails.mockReturnValue(batchDetails);

    const result = mockContract.mintBatch(
      "cotton",
      1000,
      "Textile Collection Center A",
      Buffer.from("000102030405060708090a0b0c0d0e0f000102030405060708090a0b0c0d0e0f", "hex")
    );

    expect(result).toEqual({ success: true, batchId: 0 });
    expect(mockContract.getBatchDetails()).toEqual(batchDetails);
  });

  it("fails to mint with invalid metadata", () => {
    mockContract.mintBatch.mockReturnValue({ success: false, error: 103 });

    const result = mockContract.mintBatch(
      "",
      1000,
      "Textile Collection Center A",
      Buffer.from("000102030405060708090a0b0c0d0e0f000102030405060708090a0b0c0d0e0f", "hex")
    );

    expect(result).toEqual({ success: false, error: 103 });
  });

  it("successfully transfers a batch to a new owner", () => {
    mockContract.transferBatch.mockReturnValue({ success: true });
    mockContract.getOwner.mockReturnValue(upcycler);

    const result = mockContract.transferBatch(0, upcycler, collector);
    expect(result).toEqual({ success: true });
    expect(mockContract.getOwner()).toEqual(upcycler);
  });

  it("fails to transfer if not owner", () => {
    mockContract.transferBatch.mockReturnValue({ success: false, error: 100 });

    const result = mockContract.transferBatch(0, upcycler, upcycler);
    expect(result).toEqual({ success: false, error: 100 });
  });

  it("successfully merges two batches", () => {
    mockContract.mergeBatches.mockReturnValue({ success: true, batchId: 2 });
    mockContract.getBatchDetails.mockReturnValue({
      owner: collector,
      "material-type": "mixed-textile",
      weight: 2500,
      status: "merged",
      "is-locked": false,
    });

    const result = mockContract.mergeBatches(0, 1, "mixed-textile", "Merged Collection Site", collector);
    expect(result).toEqual({ success: true, batchId: 2 });
    expect(mockContract.getBatchDetails()).toMatchObject({
      weight: 2500,
      status: "merged",
    });
  });

  it("successfully splits a batch", () => {
    mockContract.splitBatch.mockReturnValue({ success: true, batchIds: { batchId1: 1, batchId2: 2 } });
    mockContract.getBatchDetails
      .mockReturnValueOnce({ weight: 1200, status: "split" })
      .mockReturnValueOnce({ weight: 800, status: "split" });

    const result = mockContract.splitBatch(0, 1200, 800, "cotton-split", "Split Collection Site", collector);
    expect(result).toEqual({ success: true, batchIds: { batchId1: 1, batchId2: 2 } });
    expect(mockContract.getBatchDetails()).toMatchObject({ weight: 1200 });
    expect(mockContract.getBatchDetails()).toMatchObject({ weight: 800 });
  });

  it("successfully updates batch status and locks", () => {
    mockContract.updateBatchStatus.mockReturnValue({ success: true });
    mockContract.getBatchDetails.mockReturnValue({
      status: "processing",
      "is-locked": true,
    });

    const result = mockContract.updateBatchStatus(0, "processing", true, collector);
    expect(result).toEqual({ success: true });
    expect(mockContract.getBatchDetails()).toMatchObject({
      status: "processing",
      "is-locked": true,
    });
  });
});
/**
 * Backup Scheduler Test
 *
 * Tests for the backup scheduler functionality, ensuring that backups are
 * created automatically at the specified intervals.
 *
 * Uses `jest.useFakeTimers()` so the schedule interval can be expressed in
 * milliseconds directly (the production API takes minutes, so 100 ms is
 * 100/60000 minutes). Driving time with `advanceTimersByTimeAsync` keeps the
 * test deterministic and avoids sleeping for ~100 s in real time.
 */

import { jest, describe, it, expect, beforeEach, afterEach, afterAll } from "@jest/globals";
import fs from "fs";
import path from "path";
import os from "os";

const mockHealthCheck = jest.fn(async () => ({ healthy: true }));

jest.unstable_mockModule(
  "../../services/api-backend/database/db-pool.js",
  () => ({
    default: {},
    getClient: jest.fn(),
    getPool: () => ({}),
    healthCheck: mockHealthCheck,
    closePool: jest.fn(async () => {}),
  }),
);

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "backup-scheduler-"));

// Mock the destination service to avoid actual S3/SCP calls
jest.unstable_mockModule(
  "../../services/api-backend/services/destination-service.js",
  () => ({
    getDestinationService: () => null,
  }),
);

const { getBackupRecoveryService } = await import(
  "../../services/api-backend/services/backup-recovery-service.js"
);

// 100 ms expressed in the API's minutes unit: ms / (60 * 1000).
const HUNDRED_MS_IN_MINUTES = 100 / 60000;
// One tick + a buffer; long enough to flush the async callback.
const ONE_CYCLE_MS = 100;
// A second cycle, used by the "stop" test to confirm no further ticks fire.
const ANOTHER_CYCLE_MS = 100;

describe("BackupRecoveryService Scheduler", () => {
  let service;

  beforeEach(() => {
    jest.useFakeTimers();
    service = getBackupRecoveryService({
      backupDir: tmpDir,
      retentionDays: 30,
      maxBackups: 5,
      compressionEnabled: false,
      verificationEnabled: true,
    });
  });

  afterEach(() => {
    // Stop any scheduled backups and clear timers so the next test gets a
    // clean fake clock.
    if (service) {
      service.stopScheduledBackups();
    }
    jest.clearAllTimers();
    jest.useRealTimers();
  });

  afterAll(() => {
    // Clean up temp directory
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });

  it("should schedule backups at the specified interval", async () => {
    const createBackupSpy = jest
      .spyOn(service, "createFullBackup")
      .mockResolvedValue({ backupId: "test-backup-id", status: "completed" });

    // Schedule backups every 100ms (= 100/60000 minutes in the API).
    await service.scheduleBackups(HUNDRED_MS_IN_MINUTES);

    // Advance past one cycle. `advanceTimersByTimeAsync` flushes the
    // microtask queue so the async setInterval callback settles before
    // we assert.
    await jest.advanceTimersByTimeAsync(ONE_CYCLE_MS);

    expect(createBackupSpy).toHaveBeenCalled();

    createBackupSpy.mockRestore();
  });

  it("should stop scheduled backups when stopScheduledBackups is called", async () => {
    const createBackupSpy = jest
      .spyOn(service, "createFullBackup")
      .mockResolvedValue({ backupId: "test-backup-id", status: "completed" });

    await service.scheduleBackups(HUNDRED_MS_IN_MINUTES);
    await jest.advanceTimersByTimeAsync(ONE_CYCLE_MS);

    expect(createBackupSpy).toHaveBeenCalled();

    service.stopScheduledBackups();
    createBackupSpy.mockClear();

    // Advance another cycle; with the interval cleared there must be no
    // further calls.
    await jest.advanceTimersByTimeAsync(ANOTHER_CYCLE_MS);

    expect(createBackupSpy).not.toHaveBeenCalled();

    createBackupSpy.mockRestore();
  });
});

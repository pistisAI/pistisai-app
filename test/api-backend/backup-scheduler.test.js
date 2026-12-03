/**
 * Backup Scheduler Test
 *
 * Tests for the backup scheduler functionality, ensuring that backups are
 * created automatically at the specified intervals.
 */

import { jest, describe, it, expect, beforeEach, afterEach } from "@jest/globals";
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

describe("BackupRecoveryService Scheduler", () => {
  let service;

  beforeEach(() => {
    service = getBackupRecoveryService({
      backupDir: tmpDir,
      retentionDays: 30,
      maxBackups: 5,
      compressionEnabled: false,
      verificationEnabled: true,
    });
  });

  afterEach(() => {
    // Stop any scheduled backups
    if (service) {
      service.stopScheduledBackups();
    }
  });

  afterAll(() => {
    // Clean up temp directory
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });

  it("should schedule backups at the specified interval", async () => {
    // Mock createFullBackup to track calls
    const createBackupSpy = jest.spyOn(service, "createFullBackup").mockResolvedValue({
      backupId: "test-backup-id",
      status: "completed",
    });

    // Schedule backups every 100ms for testing
    await service.scheduleBackups(100/60); // Convert to minutes

    // Wait for at least one backup cycle
    await new Promise(resolve => setTimeout(resolve, 150));

    // Verify that createFullBackup was called
    expect(createBackupSpy).toHaveBeenCalled();

    // Clean up
    createBackupSpy.mockRestore();
  }, 10000); // Increase timeout for this test

  it("should stop scheduled backups when stopScheduledBackups is called", async () => {
    // Mock createFullBackup to track calls
    const createBackupSpy = jest.spyOn(service, "createFullBackup").mockResolvedValue({
      backupId: "test-backup-id",
      status: "completed",
    });

    // Schedule backups every 100ms for testing
    await service.scheduleBackups(100/60); // Convert to minutes

    // Wait for at least one backup cycle
    await new Promise(resolve => setTimeout(resolve, 150));

    // Verify that createFullBackup was called
    expect(createBackupSpy).toHaveBeenCalled();

    // Stop scheduled backups
    service.stopScheduledBackups();

    // Reset call count
    createBackupSpy.mockClear();

    // Wait for a bit more to see if any more backups are scheduled
    await new Promise(resolve => setTimeout(resolve, 200));

    // Verify that createFullBackup was not called again
    expect(createBackupSpy).not.toHaveBeenCalled();

    // Clean up
    createBackupSpy.mockRestore();
  }, 10000); // Increase timeout for this test
});
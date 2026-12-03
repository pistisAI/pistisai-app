/**
 * Backup Cleanup Test
 *
 * Tests for the backup cleanup functionality, ensuring that the newest verified
 * backup is always preserved even when it exceeds retention limits.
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

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "backup-cleanup-"));

// Mock the destination service to avoid actual S3/SCP calls
jest.unstable_mockModule(
  "../../services/api-backend/services/destination-service.js",
  () => ({
    getDestinationService: () => null,
  }),
);

const { getBackupRecoveryService, BackupStatus } = await import(
  "../../services/api-backend/services/backup-recovery-service.js"
);

describe("BackupRecoveryService Cleanup", () => {
  let service;

  beforeEach(() => {
    service = getBackupRecoveryService({
      backupDir: tmpDir,
      retentionDays: 30,
      maxBackups: 2, // Set to 2 to test the limit
      compressionEnabled: false,
      verificationEnabled: true,
    });
  });

  afterEach(() => {
    // Clean up any scheduled intervals
    if (service && service._backupInterval) {
      clearInterval(service._backupInterval);
    }
  });

  afterAll(() => {
    // Clean up temp directory
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });

  it("should preserve the newest verified backup even when it exceeds retention limits", async () => {
    // Create three backups with decreasing ages
    const oldBackupId = "old-backup";
    const middleBackupId = "middle-backup";
    const newBackupId = "new-backup";

    // Add old backup (35 days old)
    const oldDate = new Date(Date.now() - 35 * 24 * 60 * 60 * 1000);
    const oldBackupFile = path.join(tmpDir, `backup_${oldBackupId}_full.sql`);
    fs.writeFileSync(oldBackupFile, "OLD BACKUP DATA");
    service.backupMetadata.set(oldBackupId, {
      backupId: oldBackupId,
      type: "full",
      status: BackupStatus.COMPLETED,
      startTime: oldDate.toISOString(),
      endTime: oldDate.toISOString(),
      size: 14,
      checksum: "old-checksum",
      verified: true, // Verified
      filePath: oldBackupFile,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Add middle backup (20 days old)
    const middleDate = new Date(Date.now() - 20 * 24 * 60 * 60 * 1000);
    const middleBackupFile = path.join(tmpDir, `backup_${middleBackupId}_full.sql`);
    fs.writeFileSync(middleBackupFile, "MIDDLE BACKUP DATA");
    service.backupMetadata.set(middleBackupId, {
      backupId: middleBackupId,
      type: "full",
      status: BackupStatus.COMPLETED,
      startTime: middleDate.toISOString(),
      endTime: middleDate.toISOString(),
      size: 17,
      checksum: "middle-checksum",
      verified: true, // Verified
      filePath: middleBackupFile,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Add new backup (5 days old)
    const newDate = new Date(Date.now() - 5 * 24 * 60 * 60 * 1000);
    const newBackupFile = path.join(tmpDir, `backup_${newBackupId}_full.sql`);
    fs.writeFileSync(newBackupFile, "NEW BACKUP DATA");
    service.backupMetadata.set(newBackupId, {
      backupId: newBackupId,
      type: "full",
      status: BackupStatus.COMPLETED,
      startTime: newDate.toISOString(),
      endTime: newDate.toISOString(),
      size: 14,
      checksum: "new-checksum",
      verified: true, // Verified
      filePath: newBackupFile,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Run cleanup
    await service._cleanupOldBackups();

    // Verify that we still have 2 backups (maxBackups limit)
    expect(service.backupMetadata.size).toBe(2);

    // Verify that the old backup was deleted (exceeds retention)
    expect(service.backupMetadata.has(oldBackupId)).toBe(false);
    expect(fs.existsSync(oldBackupFile)).toBe(false);

    // Verify that the new backup still exists (it's the newest)
    expect(service.backupMetadata.has(newBackupId)).toBe(true);
    expect(fs.existsSync(newBackupFile)).toBe(true);

    // Verify that one of the middle backups still exists (either middle or new should remain)
    // Since new is newest, it should definitely remain
    // Middle might remain depending on the exact logic, but at least new should remain
    expect(service.backupMetadata.has(newBackupId)).toBe(true);
  });

  it("should preserve the newest verified backup when all backups exceed retention period", async () => {
    // Create three old backups that all exceed retention period
    const oldBackupId1 = "old-backups-1";
    const oldBackupId2 = "old-backups-2";
    const oldBackupId3 = "old-backups-3"; // This will be the newest

    // All backups are 40 days old (exceeds 30-day retention)
    const oldDate1 = new Date(Date.now() - 40 * 24 * 60 * 60 * 1000);
    const oldDate2 = new Date(Date.now() - 39 * 24 * 60 * 60 * 1000); // Slightly newer
    const oldDate3 = new Date(Date.now() - 38 * 24 * 60 * 60 * 1000); // Newest among the old ones

    // Add first old backup
    const oldBackupFile1 = path.join(tmpDir, `backup_${oldBackupId1}_full.sql`);
    fs.writeFileSync(oldBackupFile1, "OLD BACKUP DATA 1");
    service.backupMetadata.set(oldBackupId1, {
      backupId: oldBackupId1,
      type: "full",
      status: BackupStatus.COMPLETED,
      startTime: oldDate1.toISOString(),
      endTime: oldDate1.toISOString(),
      size: 16,
      checksum: "old-checksum-1",
      verified: true, // Verified
      filePath: oldBackupFile1,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Add second old backup (slightly newer)
    const oldBackupFile2 = path.join(tmpDir, `backup_${oldBackupId2}_full.sql`);
    fs.writeFileSync(oldBackupFile2, "OLD BACKUP DATA 2");
    service.backupMetadata.set(oldBackupId2, {
      backupId: oldBackupId2,
      type: "full",
      status: BackupStatus.COMPLETED,
      startTime: oldDate2.toISOString(),
      endTime: oldDate2.toISOString(),
      size: 16,
      checksum: "old-checksum-2",
      verified: true, // Verified
      filePath: oldBackupFile2,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Add third old backup (newest among the old ones)
    const oldBackupFile3 = path.join(tmpDir, `backup_${oldBackupId3}_full.sql`);
    fs.writeFileSync(oldBackupFile3, "OLD BACKUP DATA 3");
    service.backupMetadata.set(oldBackupId3, {
      backupId: oldBackupId3,
      type: "full",
      status: BackupStatus.COMPLETED,
      startTime: oldDate3.toISOString(),
      endTime: oldDate3.toISOString(),
      size: 16,
      checksum: "old-checksum-3",
      verified: true, // Verified (newest verified)
      filePath: oldBackupFile3,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Run cleanup
    await service._cleanupOldBackups();

    // With maxBackups = 2, we should keep 2 backups
    // The newest verified should definitely be one of them
    expect(service.backupMetadata.size).toBe(2);

    // The newest verified backup (oldBackupId3) should still exist
    expect(service.backupMetadata.has(oldBackupId3)).toBe(true);
    expect(fs.existsSync(oldBackupFile3)).toBe(true);

    // At least one other backup should still exist (but we don't care which one)
    const remainingBackups = Array.from(service.backupMetadata.values());
    expect(remainingBackups.length).toBe(2);
  });
});
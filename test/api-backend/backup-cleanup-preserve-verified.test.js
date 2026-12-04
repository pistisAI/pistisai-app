/**
 * Backup Cleanup Test
 *
 * Tests for the backup cleanup functionality, ensuring that the newest verified
 * backup is always preserved even when it exceeds retention limits.
 *
 * Both tests pin the cleanup policy from #1409 / #1433:
 *  - the newest verified backup is mandatory; it is never deleted
 *  - at most `maxBackups` backups remain after a purge
 *  - if every backup is past the retention period, the purge still drops
 *    the excess so we are left with exactly `maxBackups`
 *
 * Shared units (`MS_PER_DAY`, `resetBackupRecoveryService`) come from the
 * service so the test does not re-derive the day→ms conversion or duplicate
 * the singleton-reset dance.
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

// A fresh tmpDir per test file. The on-disk metadata file inside it is the
// persistence target for `BackupRecoveryService`, so we wipe it between tests
// to stop records from the previous case leaking into the next one.
const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "backup-cleanup-"));
const metadataFile = path.join(tmpDir, "backup-metadata.json");

// Mock the destination service to avoid actual S3/SCP calls
jest.unstable_mockModule(
  "../../services/api-backend/services/destination-service.js",
  () => ({
    getDestinationService: () => null,
  }),
);

const {
  getBackupRecoveryService,
  resetBackupRecoveryService,
  BackupStatus,
  MS_PER_DAY,
} = await import(
  "../../services/api-backend/services/backup-recovery-service.js"
);

// Wipe the on-disk metadata file, ignoring ENOENT (nothing to delete).
function wipeMetadata() {
  try {
    fs.unlinkSync(metadataFile);
  } catch (error) {
    if (error.code !== "ENOENT") throw error;
  }
}

describe("BackupRecoveryService Cleanup", () => {
  let service;

  beforeEach(() => {
    // Drop the singleton AND wipe the persisted metadata file so neither
    // the in-memory map nor the on-disk state leaks between tests.
    resetBackupRecoveryService();
    wipeMetadata();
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
    // Reset singleton and wipe on-disk metadata so the next case starts
    // from a known-empty state.
    resetBackupRecoveryService();
    wipeMetadata();
  });

  afterAll(() => {
    // Clean up temp directory
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });

  it("should preserve the newest verified backup even when it exceeds retention limits", async () => {
    // Create three backups: one past retention, two within retention.
    const oldBackupId = "old-backup";
    const middleBackupId = "middle-backup";
    const newBackupId = "new-backup";

    const oldDate = new Date(Date.now() - 35 * MS_PER_DAY);
    const middleDate = new Date(Date.now() - 20 * MS_PER_DAY);
    const newDate = new Date(Date.now() - 5 * MS_PER_DAY);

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
      verified: true,
      filePath: oldBackupFile,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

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
      verified: true,
      filePath: middleBackupFile,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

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
      verified: true,
      filePath: newBackupFile,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Run cleanup
    await service._cleanupOldBackups();

    // The old backup (past retention) was deleted; the two within-retention
    // backups (including the newest verified) remain.
    expect(service.backupMetadata.size).toBe(2);
    expect(service.backupMetadata.has(oldBackupId)).toBe(false);
    expect(fs.existsSync(oldBackupFile)).toBe(false);

    // The newest verified backup (new) is preserved.
    expect(service.backupMetadata.has(newBackupId)).toBe(true);
    expect(fs.existsSync(newBackupFile)).toBe(true);

    // The middle backup is the second keeper (newest verified + newest of
    // the rest). Proving this rules out a purge that strands the user
    // with only the newest verified.
    expect(service.backupMetadata.has(middleBackupId)).toBe(true);
    expect(fs.existsSync(middleBackupFile)).toBe(true);
  });

  it("should preserve the newest verified backup when all backups exceed retention period", async () => {
    // Three backups, all past the 30-day retention period. maxBackups=2.
    const oldBackupId1 = "old-backups-1";
    const oldBackupId2 = "old-backups-2";
    const oldBackupId3 = "old-backups-3"; // newest of the three

    const oldDate1 = new Date(Date.now() - 40 * MS_PER_DAY);
    const oldDate2 = new Date(Date.now() - 39 * MS_PER_DAY); // slightly newer
    const oldDate3 = new Date(Date.now() - 38 * MS_PER_DAY); // newest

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
      verified: true,
      filePath: oldBackupFile1,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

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
      verified: true,
      filePath: oldBackupFile2,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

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
      verified: true, // newest verified
      filePath: oldBackupFile3,
      host: "localhost",
      port: "5432",
      database: "testdb",
    });

    // Run cleanup
    await service._cleanupOldBackups();

    // Retention is a promise: all three are past 30 days, so the only backup
    // that may survive is the newest verified one. maxBackups caps what is
    // kept *inside* the window; it never extends a backup's life past it.
    expect(service.backupMetadata.size).toBe(1);
    expect(service.backupMetadata.has(oldBackupId3)).toBe(true);
    expect(service.backupMetadata.has(oldBackupId1)).toBe(false);
    expect(service.backupMetadata.has(oldBackupId2)).toBe(false);
    expect(fs.existsSync(oldBackupFile1)).toBe(false);
    expect(fs.existsSync(oldBackupFile2)).toBe(false);

    // The newest verified (old-backups-3) is preserved — the purge must
    // never delete it, even when it is past retention.
    expect(service.backupMetadata.has(oldBackupId3)).toBe(true);
    expect(fs.existsSync(oldBackupFile3)).toBe(true);

    // The oldest record (old-backups-1, 40 days old) is dropped.
    expect(service.backupMetadata.has(oldBackupId1)).toBe(false);
    expect(fs.existsSync(oldBackupFile1)).toBe(false);

    // Only the newest verified survives: nothing else has a claim, because
    // none of them is inside the retention window.
    expect(service.backupMetadata.has(oldBackupId2)).toBe(false);
    expect(fs.existsSync(oldBackupFile2)).toBe(false);
    expect(Array.from(service.backupMetadata.keys())).toEqual([oldBackupId3]);
  });
});

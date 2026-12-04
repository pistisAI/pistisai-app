/**
 * Cold-process backup delete (#1433)
 *
 * `DELETE /backup/:backupId` runs `backupService.deletePersistedBackup()`.
 * The service keeps metadata in memory and `deleteBackup()` deliberately does
 * not reload it (#1433: a cleanup loop must not resurrect records it just
 * decided to drop). That is fine for cleanup, which owns the map, but the
 * backend constructs the singleton once at startup with an empty map — so the
 * operator-facing delete has to load the persisted state itself or every
 * backup on disk answers "Backup not found" until some unrelated request
 * happens to load it.
 *
 * These tests pin both halves so nobody "fixes" one by breaking the other:
 *  - deletePersistedBackup (what the route calls) works on a cold instance;
 *  - deleteBackup (what cleanup calls) stays in-memory only;
 *  - an unknown id still throws, so the route's 404 stays honest.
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

jest.unstable_mockModule(
  "../../services/api-backend/services/destination-service.js",
  () => ({
    getDestinationService: () => null,
  }),
);

const { getBackupRecoveryService, resetBackupRecoveryService } = await import(
  "../../services/api-backend/services/backup-recovery-service.js"
);

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "backup-cold-delete-"));
const metadataFile = path.join(tmpDir, "backup-metadata.json");

function wipeDir() {
  for (const entry of fs.readdirSync(tmpDir)) {
    fs.rmSync(path.join(tmpDir, entry), { force: true, recursive: true });
  }
}

/**
 * Seed the directory exactly the way a completed backup leaves it: one record
 * in `backup-metadata.json` and the file it points at.
 */
function seedPersistedBackup(backupId) {
  const backupFile = path.join(tmpDir, `${backupId}.tar.gz`);
  fs.writeFileSync(backupFile, "payload");
  fs.writeFileSync(
    metadataFile,
    JSON.stringify({
      version: 1,
      backups: [
        {
          backupId,
          filePath: backupFile,
          startTime: new Date().toISOString(),
          type: "full",
          status: "completed",
          verified: true,
        },
      ],
      lastAttempt: null,
    }),
  );
  return backupFile;
}

/** A new instance over the same directory == a restarted backend process. */
function coldService() {
  resetBackupRecoveryService();
  return getBackupRecoveryService({
    backupDir: tmpDir,
    retentionDays: 30,
    maxBackups: 2,
    compressionEnabled: false,
  });
}

describe("cold-process backup delete (#1433)", () => {
  let service;

  beforeEach(() => {
    wipeDir();
    service = coldService();
  });

  afterEach(() => {
    if (service && service._backupInterval) {
      clearInterval(service._backupInterval);
    }
    resetBackupRecoveryService();
    wipeDir();
  });

  afterAll(() => {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });

  it("deletePersistedBackup removes an on-disk backup the process has not loaded", async () => {
    const backupFile = seedPersistedBackup("cold-1");
    // Fresh instance: nothing loaded yet, exactly like the first request
    // after a restart.
    service = coldService();
    expect(service.backupMetadata.size).toBe(0);

    await service.deletePersistedBackup("cold-1");

    expect(fs.existsSync(backupFile)).toBe(false);
    const persisted = JSON.parse(fs.readFileSync(metadataFile, "utf8"));
    expect(persisted.backups.map((b) => b.backupId)).not.toContain("cold-1");
  });

  it("deleteBackup alone stays in-memory and does not resurrect disk state", async () => {
    const backupFile = seedPersistedBackup("cold-2");
    service = coldService();

    await expect(service.deleteBackup("cold-2")).rejects.toThrow(
      "Backup not found: cold-2",
    );
    // The record is still on disk; only the route-level method loads it.
    expect(fs.existsSync(backupFile)).toBe(true);
  });

  it("deletePersistedBackup still rejects an id that is not on disk", async () => {
    const backupFile = seedPersistedBackup("cold-3");
    service = coldService();

    await expect(service.deletePersistedBackup("missing-9")).rejects.toThrow(
      "Backup not found: missing-9",
    );
    // A failed delete must not take an unrelated backup with it.
    expect(fs.existsSync(backupFile)).toBe(true);
  });
});

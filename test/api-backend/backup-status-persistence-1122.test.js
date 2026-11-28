/**
 * Backup status survives restarts and records failed runs (#1122).
 *
 * A "restart" is a new service instance on the same backup directory.
 */

import { jest, describe, it, expect, beforeEach, afterEach } from "@jest/globals";
import fs from "fs";
import os from "os";
import path from "path";
import crypto from "crypto";

jest.unstable_mockModule(
  "../../services/api-backend/database/db-pool.js",
  () => ({ default: {}, getClient: jest.fn(), getPool: () => ({}) }),
);

const { BackupRecoveryService } = await import(
  "../../services/api-backend/services/backup-recovery-service.js"
);
const logger = (await import("../../services/api-backend/logger.js")).default;

let dir;
const make = () => new BackupRecoveryService({ backupDir: dir });

function addBackup(service, id, content = "SELECT 1;\n") {
  const filePath = path.join(dir, `backup_${id}_full.sql`);
  fs.writeFileSync(filePath, content);
  const at = new Date().toISOString();
  service.backupMetadata.set(id, {
    backupId: id,
    type: "full",
    status: "completed",
    startTime: at,
    endTime: at,
    size: Buffer.byteLength(content),
    checksum: crypto.createHash("sha256").update(content).digest("hex"),
    verified: false,
    filePath,
    host: "db.internal.invalid",
    database: "secret_db_name",
  });
}

beforeEach(() => {
  dir = fs.mkdtempSync(path.join(os.tmpdir(), "backup-persist-"));
});
afterEach(() => {
  jest.restoreAllMocks();
  delete process.env.DB_PASSWORD;
  fs.rmSync(dir, { recursive: true, force: true });
});

describe("backup status persistence", () => {
  it("keeps backup and verification status after a restart", async () => {
    const first = make();
    await first._ensureLoaded();
    addBackup(first, "b1");
    await first.verifyBackup("b1");

    const second = make();
    const s = await second.getStatus();
    expect(s.lastSuccessfulBackup.backupId).toBe("b1");
    expect(s.backupCount).toBe(1);
    expect(s.lastVerification.result).toBe("passed");
    expect(s.backupFile).toBe("present");
    expect(s.restoreReadiness.ready).toBe(true);
  });

  it("writes atomically: no temp file is left and the mode follows the directory", async () => {
    fs.chmodSync(dir, 0o750);
    const s1 = make();
    await s1._ensureLoaded();
    addBackup(s1, "b1");
    await s1.verifyBackup("b1");
    expect(fs.readdirSync(dir).filter((f) => f.endsWith(".tmp"))).toEqual([]);
    const mode = fs.statSync(path.join(dir, "backup-metadata.json")).mode & 0o777;
    expect(mode).toBe(0o750 & 0o666);
  });

  it("marks a backup whose file vanished as missing instead of dropping it", async () => {
    const first = make();
    await first._ensureLoaded();
    addBackup(first, "b1");
    await first.verifyBackup("b1");
    fs.unlinkSync(first.backupMetadata.get("b1").filePath);

    const second = make();
    const s = await second.getStatus();
    expect(s.backupCount).toBe(1);
    expect(s.backupFile).toBe("missing");
    expect(s.restoreReadiness.ready).toBe(false);
    expect(s.restoreReadiness.reasons).toContain("file_missing");
    expect(second.backupMetadata.get("b1").fileMissing).toBe(true);
  });

  it("starts empty with a warning when the metadata file is corrupt", async () => {
    fs.writeFileSync(path.join(dir, "backup-metadata.json"), "{not json");
    const warn = jest.spyOn(logger, "warn").mockImplementation(() => {});
    const s = await make().getStatus();
    expect(s.lastSuccessfulBackup).toBeNull();
    expect(s.backupCount).toBe(0);
    expect(s.lastAttempt).toBeNull();
    expect(s.restoreReadiness.reasons).toEqual(["no_backup"]);
    expect(warn).toHaveBeenCalled();
  });

  it("starts empty when the metadata file has an unexpected shape", async () => {
    fs.writeFileSync(path.join(dir, "backup-metadata.json"), '{"backups":5}');
    const warn = jest.spyOn(logger, "warn").mockImplementation(() => {});
    const s = await make().getStatus();
    expect(s.backupCount).toBe(0);
    expect(warn).toHaveBeenCalled();
  });

  it("records a failed run with a fixed reason code and keeps it after a restart", async () => {
    process.env.DB_PASSWORD = "super-secret-password";
    const first = make();
    jest
      .spyOn(first, "_spawnWithCompression")
      .mockRejectedValue(
        new Error(`pg_dump exited with code 1 for ${dir} postgres://u:super-secret-password@host/db`),
      );
    await expect(first.createFullBackup()).rejects.toThrow();

    const s = await make().getStatus();
    expect(s.lastAttempt.ok).toBe(false);
    expect(s.lastAttempt.reason).toBe("dump_failed");
    expect(typeof s.lastAttempt.at).toBe("string");
    expect(Object.keys(s.lastAttempt).sort()).toEqual(["at", "ok", "reason"]);
    expect(s.lastSuccessfulBackup).toBeNull();
  });

  it("maps timeouts and missing tools to fixed codes", async () => {
    const svc = make();
    const spy = jest.spyOn(svc, "_spawnWithCompression");
    spy.mockRejectedValueOnce(new Error("pg_dump timed out after 300s"));
    await expect(svc.createFullBackup()).rejects.toThrow();
    expect((await svc.getStatus()).lastAttempt.reason).toBe("timeout");

    const enoent = Object.assign(new Error("spawn pg_dump ENOENT"), {
      code: "ENOENT",
      syscall: "spawn pg_dump",
    });
    spy.mockRejectedValueOnce(enoent);
    await expect(svc.createFullBackup()).rejects.toThrow();
    expect((await svc.getStatus()).lastAttempt.reason).toBe("tool_missing");
  });

  it("records a successful run as lastAttempt ok", async () => {
    const svc = make();
    jest
      .spyOn(svc, "_spawnWithCompression")
      .mockImplementation(async (_c, _a, out) => fs.writeFileSync(out, "dump"));
    await svc.createFullBackup();
    const s = await make().getStatus();
    expect(s.lastAttempt).toEqual({
      at: expect.any(String),
      ok: true,
      reason: null,
    });
    expect(s.backupCount).toBe(1);
  });

  it("exposes no paths, hosts or credentials in status", async () => {
    process.env.DB_PASSWORD = "super-secret-password";
    const first = make();
    await first._ensureLoaded();
    addBackup(first, "b1");
    await first.verifyBackup("b1");
    jest
      .spyOn(first, "_spawnWithCompression")
      .mockRejectedValue(new Error(`boom ${dir} super-secret-password`));
    await expect(first.createFullBackup()).rejects.toThrow();

    const text = JSON.stringify(await make().getStatus());
    for (const forbidden of [
      dir,
      "filePath",
      "db.internal.invalid",
      "secret_db_name",
      "super-secret-password",
      "backup-metadata",
    ]) {
      expect(text).not.toContain(forbidden);
    }
  });

  it("reports lastAttempt null when nothing was recorded and keeps old fields", async () => {
    const s = await make().getStatus();
    expect(s.lastAttempt).toBeNull();
    for (const k of [
      "lastSuccessfulBackup",
      "lastVerification",
      "backupFile",
      "backupCount",
      "retention",
      "verificationMethod",
      "restoreReadiness",
      "metadataSource",
    ]) {
      expect(s).toHaveProperty(k);
    }
  });

  it("serializes overlapping persists and ends with valid, latest state", async () => {
    const svc = make();
    await svc._ensureLoaded();
    const writes = [];
    for (let i = 0; i < 20; i++) {
      addBackup(svc, `b${i}`);
      writes.push(svc._persist());
    }
    await Promise.all(writes);
    expect(fs.readdirSync(dir).filter((f) => f.endsWith(".tmp"))).toEqual([]);
    const saved = JSON.parse(
      fs.readFileSync(path.join(dir, "backup-metadata.json"), "utf8"),
    );
    expect(saved.backups).toHaveLength(20);
    expect((await make().getStatus()).backupCount).toBe(20);
  });
});

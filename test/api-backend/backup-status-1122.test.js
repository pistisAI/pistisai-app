/**
 * Read-only backup status (#1122, first step).
 *
 * The router and the backup service are the real ones, and backups are real
 * files in a temporary directory. Token validation and the database pool are
 * mocked: the bearer token names the caller, and only "admin" has the admin
 * role claim.
 */

import { jest, describe, it, expect, beforeEach, afterAll } from "@jest/globals";
import fs from "fs";
import os from "os";
import path from "path";
import crypto from "crypto";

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
  "../../services/api-backend/middleware/auth.js",
  () => ({
    authenticateJWT: (req, res, next) => {
      const header = req.headers.authorization || "";
      if (!header.startsWith("Bearer ")) {
        return res.status(401).json({ error: "No token" });
      }
      const sub = header.slice(7);
      req.auth = {
        payload: { sub, ...(sub === "admin" ? { role: "admin" } : {}) },
      };
      req.user = { sub };
      next();
    },
    // Same role check as middleware/auth.js requireAdmin.
    requireAdmin: (req, res, next) => {
      if (req.auth?.payload?.role !== "admin") {
        return res
          .status(403)
          .json({ error: "Admin access required", code: "FORBIDDEN" });
      }
      next();
    },
  }),
);

const request = (await import("supertest")).default;
const express = (await import("express")).default;
const { getBackupRecoveryService, BackupStatus } = await import(
  "../../services/api-backend/services/backup-recovery-service.js"
);
const backupRoutes = (
  await import("../../services/api-backend/routes/backup-recovery.js")
).default;

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "backup-status-"));
const service = getBackupRecoveryService();

function buildApp() {
  const app = express();
  app.use(express.json());
  app.use("/backup-recovery", backupRoutes);
  return app;
}

/** Register a real backup file and metadata, as createFullBackup would. */
function addBackup(id, { content = "SELECT 1;\n", ageMs = 0 } = {}) {
  const filePath = path.join(tmpDir, `backup_${id}_full.sql`);
  fs.writeFileSync(filePath, content);
  const start = new Date(Date.now() - ageMs);
  service.backupMetadata.set(id, {
    backupId: id,
    type: "full",
    status: BackupStatus.COMPLETED,
    startTime: start.toISOString(),
    endTime: start.toISOString(),
    size: Buffer.byteLength(content),
    checksum: crypto.createHash("sha256").update(content).digest("hex"),
    verified: false,
    filePath,
    host: "db.internal.invalid",
    port: "5432",
    database: "secret_db_name",
  });
  return filePath;
}

const get = (app, token) => {
  const req = request(app).get("/backup-recovery/backup/status");
  return token ? req.set("Authorization", `Bearer ${token}`) : req;
};

describe("GET /backup-recovery/backup/status", () => {
  let app;

  beforeEach(() => {
    service.backupMetadata.clear();
    mockHealthCheck.mockClear();
    mockHealthCheck.mockResolvedValue({ healthy: true });
    app = buildApp();
  });

  afterAll(() => {
    fs.rmSync(tmpDir, { recursive: true, force: true });
  });

  it("rejects a request without a token", async () => {
    const res = await get(app);
    expect(res.status).toBe(401);
  });

  it("rejects a signed-in user who is not an admin", async () => {
    addBackup("b1");
    const res = await get(app, "user-a");
    expect(res.status).toBe(403);
    expect(res.body.status).toBeUndefined();
  });

  it("reports not ready when there are no backups", async () => {
    const res = await get(app, "admin");
    expect(res.status).toBe(200);
    const s = res.body.status;
    expect(s.lastSuccessfulBackup).toBeNull();
    expect(s.lastVerification.result).toBe("not_run");
    expect(s.backupCount).toBe(0);
    expect(s.restoreReadiness.ready).toBe(false);
    expect(s.restoreReadiness.reasons).toEqual(["no_backup"]);
    expect(s.retention).toEqual({
      retentionDays: service.retentionDays,
      maxBackups: service.maxBackups,
    });
    expect(s.instance.databaseReachable).toBe(true);
    expect(s.instance.services).toEqual(["api-backend"]);
    expect(typeof s.instance.appVersion).toBe("string");
  });

  it("reports an unverified backup as not ready", async () => {
    addBackup("b1");
    const res = await get(app, "admin");
    const s = res.body.status;
    expect(s.lastSuccessfulBackup.backupId).toBe("b1");
    expect(s.restoreReadiness.ready).toBe(false);
    expect(s.restoreReadiness.reasons).toEqual(["not_verified"]);
  });

  it("reports a verified backup as restore ready with its age", async () => {
    addBackup("b1", { ageMs: 2 * 3600 * 1000 });
    await service.verifyBackup("b1");
    const res = await get(app, "admin");
    const s = res.body.status;
    expect(s.lastSuccessfulBackup.backupId).toBe("b1");
    expect(s.lastSuccessfulBackup.ageSeconds).toBeGreaterThanOrEqual(7200);
    expect(s.lastSuccessfulBackup.ageSeconds).toBeLessThan(7300);
    expect(s.lastVerification.result).toBe("passed");
    expect(s.backupFile).toBe("present");
    expect(s.restoreReadiness).toEqual({
      ready: true,
      reasons: [],
      restoreTested: false,
    });
  });

  it("uses the newest successful backup", async () => {
    addBackup("old", { ageMs: 5 * 3600 * 1000 });
    addBackup("new", { ageMs: 1000 });
    const res = await get(app, "admin");
    expect(res.body.status.lastSuccessfulBackup.backupId).toBe("new");
    expect(res.body.status.backupCount).toBe(2);
  });

  it("reports a failed verification and not ready", async () => {
    const file = addBackup("b1");
    fs.writeFileSync(file, "tampered");
    await expect(service.verifyBackup("b1")).rejects.toThrow(/checksum/);
    const res = await get(app, "admin");
    const s = res.body.status;
    expect(s.lastVerification.result).toBe("failed");
    expect(s.lastVerification.reason).toBe("checksum_mismatch");
    expect(s.restoreReadiness.ready).toBe(false);
    expect(s.restoreReadiness.reasons).toEqual(["verification_failed"]);
  });

  it("reports not ready when the verified backup file is gone", async () => {
    const file = addBackup("b1");
    await service.verifyBackup("b1");
    fs.unlinkSync(file);
    const res = await get(app, "admin");
    const s = res.body.status;
    expect(s.backupFile).toBe("missing");
    expect(s.restoreReadiness.ready).toBe(false);
    expect(s.restoreReadiness.reasons).toEqual(["file_missing"]);
  });

  it("reports the database as unreachable without exposing the error", async () => {
    mockHealthCheck.mockResolvedValue({
      healthy: false,
      error: "connect ECONNREFUSED 10.0.0.9:5432",
    });
    const res = await get(app, "admin");
    expect(res.body.status.instance.databaseReachable).toBe(false);
    expect(JSON.stringify(res.body)).not.toContain("ECONNREFUSED");
  });

  it("does not run, verify, restore or delete anything", async () => {
    const file = addBackup("b1");
    const before = fs.readdirSync(tmpDir).sort();
    const spies = [
      jest.spyOn(service, "createFullBackup"),
      jest.spyOn(service, "verifyBackup"),
      jest.spyOn(service, "restoreFromBackup"),
      jest.spyOn(service, "deleteBackup"),
    ];
    await get(app, "admin");
    spies.forEach((spy) => expect(spy).not.toHaveBeenCalled());
    spies.forEach((spy) => spy.mockRestore());
    expect(fs.readdirSync(tmpDir).sort()).toEqual(before);
    expect(service.backupMetadata.get("b1").verified).toBe(false);
    expect(fs.existsSync(file)).toBe(true);
  });

  it("leaks no paths, hosts, ports, database names or credentials", async () => {
    process.env.DB_PASSWORD = "super-secret-password";
    process.env.DB_USER = "svc-user-name";
    try {
      addBackup("b1");
      await service.verifyBackup("b1");
      const res = await get(app, "admin");
      const text = JSON.stringify(res.body);
      for (const forbidden of [
        tmpDir,
        "filePath",
        "db.internal.invalid",
        "secret_db_name",
        "5432",
        "super-secret-password",
        "svc-user-name",
        service.backupMetadata.get("b1").checksum,
      ]) {
        expect(text).not.toContain(forbidden);
      }
    } finally {
      delete process.env.DB_PASSWORD;
      delete process.env.DB_USER;
    }
  });
});

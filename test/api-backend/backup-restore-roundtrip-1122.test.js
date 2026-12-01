/**
 * Backup -> verify -> restore round trip against a real Postgres (#1122).
 *
 * Uses the real BackupRecoveryService code paths (pg_dump, SHA-256 verify,
 * psql restore) against a throwaway database that this test creates and drops.
 * It is NOT part of the default Jest runs: it needs a Postgres server and the
 * pg_dump/psql client tools. Run it with `npm run test:restore-roundtrip` in
 * services/api-backend (CI job: "Backup restore round trip").
 *
 * Required environment (dummy, job-local values only):
 *   RESTORE_ROUNDTRIP=1  explicit opt-in
 *   DB_HOST, DB_PORT, DB_USER, DB_PASSWORD  an admin-capable Postgres role
 * The test never touches a database other than the scratch one it creates.
 */

import { describe, it, expect, beforeAll, afterAll } from "@jest/globals";
import crypto from "crypto";
import fs from "fs";
import os from "os";
import path from "path";
import pg from "pg";

// Fail loudly (not skip) so a misconfigured job cannot pass by running nothing.
if (process.env.RESTORE_ROUNDTRIP !== "1") {
  throw new Error(
    "backup-restore-roundtrip needs RESTORE_ROUNDTRIP=1 and a throwaway Postgres (DB_HOST, DB_PORT, DB_USER, DB_PASSWORD); run npm run test:restore-roundtrip",
  );
}
for (const name of ["DB_HOST", "DB_PORT", "DB_USER", "DB_PASSWORD"]) {
  if (!process.env[name]) {
    throw new Error(`backup-restore-roundtrip: ${name} is not set`);
  }
}

const scratchDb = `restore_roundtrip_${crypto.randomBytes(4).toString("hex")}`;
const connection = {
  host: process.env.DB_HOST,
  port: parseInt(process.env.DB_PORT, 10),
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
};

// The service and the db pool read DB_NAME from the environment, so point it
// at the scratch database before they are imported.
process.env.DB_NAME = scratchDb;
process.env.DB_POOL_MIN = "0";
process.env.DB_POOL_MAX = "2";

let admin;
let db;
let backupDir;
let service;
let closePool;

beforeAll(async () => {
  admin = new pg.Client({ ...connection, database: "postgres" });
  await admin.connect();
  await admin.query(`CREATE DATABASE ${scratchDb}`);

  db = new pg.Client({ ...connection, database: scratchDb });
  await db.connect();

  backupDir = fs.mkdtempSync(path.join(os.tmpdir(), "restore-roundtrip-"));

  const mod =
    await import("../../services/api-backend/services/backup-recovery-service.js");
  ({ closePool } =
    await import("../../services/api-backend/database/db-pool.js"));
  service = new mod.BackupRecoveryService({ backupDir });
  await service.initialize();
}, 60000);

afterAll(async () => {
  try {
    if (db) {
      await db.end();
    }
    if (closePool) {
      await closePool();
    }
    if (admin) {
      await admin.query(`DROP DATABASE IF EXISTS ${scratchDb} WITH (FORCE)`);
      await admin.end();
    }
  } finally {
    if (backupDir) {
      fs.rmSync(backupDir, { recursive: true, force: true });
    }
  }
}, 60000);

describe("backup restore round trip (real Postgres)", () => {
  it("restores a seeded row after the table is dropped", async () => {
    await db.query(
      "CREATE TABLE roundtrip_items (id integer PRIMARY KEY, label text NOT NULL)",
    );
    await db.query("INSERT INTO roundtrip_items VALUES ($1, $2)", [
      1,
      "survives-restore",
    ]);

    const backup = await service.createFullBackup();
    expect(backup.status).toBe("completed");
    expect(backup.size).toBeGreaterThan(0);
    expect(backup.filePath.endsWith(".gz")).toBe(true);

    const verification = await service.verifyBackup(backup.backupId);
    expect(verification.verified).toBe(true);
    expect(verification.checksum).toBe(backup.checksum);

    // The real file hashes to the recorded checksum.
    const onDisk = crypto
      .createHash("sha256")
      .update(fs.readFileSync(backup.filePath))
      .digest("hex");
    expect(onDisk).toBe(backup.checksum);

    // Lose the data.
    await db.query("DROP TABLE roundtrip_items");
    await expect(db.query("SELECT * FROM roundtrip_items")).rejects.toThrow(
      /does not exist/,
    );

    const recovery = await service.restoreFromBackup(backup.backupId);
    expect(recovery.status).toBe("completed");

    const { rows } = await db.query(
      "SELECT id, label FROM roundtrip_items ORDER BY id",
    );
    expect(rows).toEqual([{ id: 1, label: "survives-restore" }]);
  }, 120000);

  it("refuses to restore a tampered backup", async () => {
    const backup = await service.createFullBackup();
    fs.appendFileSync(backup.filePath, "tampered");

    await expect(service.verifyBackup(backup.backupId)).rejects.toThrow(
      /checksum mismatch/,
    );
    await expect(service.restoreFromBackup(backup.backupId)).rejects.toThrow(
      /verified/,
    );
  }, 120000);
});

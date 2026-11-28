/**
 * Audit logs and security events older than the retention period (90 days by
 * default, AUDIT_RETENTION_DAYS) are deleted in batches; only counts are
 * logged.
 */
import { describe, expect, it, jest } from "@jest/globals";

import {
  DEFAULT_RETENTION_DAYS,
  RETENTION_TABLES,
  getRetentionDays,
  purgeExpiredRecords,
} from "../../services/api-backend/services/retention-purge.js";

/** Mock pool: `counts[table]` is a list of rowCounts returned per DELETE. */
function makePool({ counts = {}, missing = [], failing = [] } = {}) {
  const queries = [];
  const remaining = Object.fromEntries(
    Object.entries(counts).map(([k, v]) => [k, [...v]]),
  );
  return {
    queries,
    async query(sql, params) {
      queries.push({ sql, params });
      if (sql.includes("to_regclass")) {
        return { rows: [{ exists: !missing.includes(params[0]) }] };
      }
      const table = /DELETE FROM (\w+)/.exec(sql)[1];
      if (failing.includes(table)) {
        const err = new Error("secret row content should never be logged");
        err.code = "XX000";
        throw err;
      }
      return { rowCount: (remaining[table] || []).shift() ?? 0 };
    },
  };
}

describe("getRetentionDays", () => {
  it("defaults to 90", () => {
    expect(DEFAULT_RETENTION_DAYS).toBe(90);
    expect(getRetentionDays({})).toBe(90);
    expect(getRetentionDays({ AUDIT_RETENTION_DAYS: "" })).toBe(90);
  });

  it("reads AUDIT_RETENTION_DAYS", () => {
    expect(getRetentionDays({ AUDIT_RETENTION_DAYS: "30" })).toBe(30);
  });

  it.each(["0", "-5", "abc", "1.5"])("ignores invalid value %s", (v) => {
    expect(getRetentionDays({ AUDIT_RETENTION_DAYS: v })).toBe(90);
  });
});

describe("purgeExpiredRecords", () => {
  it("covers audit and security tables", () => {
    expect(RETENTION_TABLES).toEqual(
      expect.arrayContaining(["audit_logs", "auth_audit_logs", "security_events"]),
    );
  });

  it("deletes rows older than the cutoff with bound parameters", async () => {
    const pool = makePool({ counts: { audit_logs: [3] } });
    const summary = await purgeExpiredRecords(pool, { retentionDays: 90 });
    const del = pool.queries.find((q) => q.sql.includes("DELETE FROM audit_logs"));
    expect(del.sql).toContain("created_at < NOW() - make_interval(days => $1::int)");
    expect(del.params).toEqual([90, 1000]);
    expect(summary.deleted.audit_logs).toBe(3);
  });

  it("repeats full batches until a short batch, and caps batches per table", async () => {
    const pool = makePool({ counts: { security_events: [2, 2, 1] } });
    const summary = await purgeExpiredRecords(pool, {
      retentionDays: 90,
      batchSize: 2,
    });
    expect(summary.deleted.security_events).toBe(5);

    const endless = makePool({ counts: { audit_logs: [2, 2, 2, 2, 2, 2] } });
    const capped = await purgeExpiredRecords(endless, {
      batchSize: 2,
      maxBatches: 3,
    });
    expect(capped.deleted.audit_logs).toBe(6);
  });

  it("skips missing tables and keeps going when one table fails", async () => {
    const logger = { info: jest.fn(), error: jest.fn() };
    const pool = makePool({
      missing: ["admin_audit_logs"],
      failing: ["auth_audit_logs"],
      counts: { audit_logs: [1], security_events: [4] },
    });
    const summary = await purgeExpiredRecords(pool, { logger });
    expect(summary.skipped).toEqual(["admin_audit_logs"]);
    expect(summary.failed).toEqual(["auth_audit_logs"]);
    expect(summary.deleted).toMatchObject({ audit_logs: 1, security_events: 4 });
  });

  it("logs counts only, never row content or error messages", async () => {
    const logger = { info: jest.fn(), error: jest.fn() };
    const pool = makePool({
      failing: ["auth_audit_logs"],
      counts: { audit_logs: [2] },
    });
    await purgeExpiredRecords(pool, { logger });
    const logged = JSON.stringify([
      ...logger.info.mock.calls,
      ...logger.error.mock.calls,
    ]);
    expect(logged).toContain('"audit_logs":2');
    expect(logged).not.toContain("secret row content");
  });

  it("stays quiet when nothing was deleted", async () => {
    const logger = { info: jest.fn(), error: jest.fn() };
    await purgeExpiredRecords(makePool(), { logger });
    expect(logger.info).not.toHaveBeenCalled();
  });
});

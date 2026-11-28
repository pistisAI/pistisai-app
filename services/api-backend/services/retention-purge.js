/**
 * Retention purge for audit logs and security events.
 *
 * Rows older than the retention period (default 90 days, override with
 * AUDIT_RETENTION_DAYS) are deleted in small batches so a large backlog never
 * holds a long lock. Only counts are logged, never row content.
 *
 * Table names are constants, never user input; the cutoff and batch size are
 * passed as query parameters.
 */

export const DEFAULT_RETENTION_DAYS = 90;
export const DEFAULT_BATCH_SIZE = 1000;
export const DEFAULT_MAX_BATCHES_PER_TABLE = 50;

/** Tables with an id and a created_at column that hold audit or security records. */
export const RETENTION_TABLES = Object.freeze([
  'audit_logs',
  'auth_audit_logs',
  'security_events',
  'admin_audit_logs',
]);

/**
 * Retention period in days from AUDIT_RETENTION_DAYS. Anything that is not a
 * positive integer falls back to the default so a typo cannot zero the
 * retention window.
 */
export function getRetentionDays(env = process.env) {
  const raw = env?.AUDIT_RETENTION_DAYS;
  if (raw === undefined || raw === null || String(raw).trim() === '') {
    return DEFAULT_RETENTION_DAYS;
  }
  const parsed = Number(raw);
  if (!Number.isInteger(parsed) || parsed < 1) {
    return DEFAULT_RETENTION_DAYS;
  }
  return parsed;
}

async function tableExists(pool, table) {
  const { rows } = await pool.query(
    'SELECT to_regclass($1) IS NOT NULL AS exists',
    [table],
  );
  return Boolean(rows?.[0]?.exists);
}

/**
 * Delete expired rows from every retention table reachable through `pool`
 * (anything with a `query(sql, params)` method). Tables missing from this
 * database are skipped. One failing table does not stop the others.
 *
 * @returns {Promise<{retentionDays: number, deleted: Object<string, number>, skipped: string[], failed: string[]}>}
 */
export async function purgeExpiredRecords(pool, options = {}) {
  const retentionDays = options.retentionDays ?? getRetentionDays();
  const batchSize = options.batchSize ?? DEFAULT_BATCH_SIZE;
  const maxBatches = options.maxBatches ?? DEFAULT_MAX_BATCHES_PER_TABLE;
  const logger = options.logger;
  const summary = { retentionDays, deleted: {}, skipped: [], failed: [] };

  for (const table of RETENTION_TABLES) {
    try {
      if (!(await tableExists(pool, table))) {
        summary.skipped.push(table);
        continue;
      }
      let total = 0;
      for (let batch = 0; batch < maxBatches; batch++) {
        const res = await pool.query(
          `DELETE FROM ${table}
            WHERE id IN (
              SELECT id FROM ${table}
               WHERE created_at < NOW() - make_interval(days => $1::int)
               ORDER BY created_at
               LIMIT $2
            )`,
          [retentionDays, batchSize],
        );
        const count = res?.rowCount ?? 0;
        total += count;
        if (count < batchSize) {
          break;
        }
      }
      summary.deleted[table] = total;
    } catch (error) {
      summary.failed.push(table);
      logger?.error?.('Retention purge failed for table', {
        table,
        errorCode: error?.code || 'unknown',
      });
    }
  }

  const totalDeleted = Object.values(summary.deleted).reduce(
    (sum, n) => sum + n,
    0,
  );
  if (totalDeleted > 0) {
    logger?.info?.('Retention purge removed expired audit records', {
      retentionDays,
      deleted: summary.deleted,
    });
  }
  return summary;
}

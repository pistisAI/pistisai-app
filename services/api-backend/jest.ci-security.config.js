import base from './jest.config.js';

/** CI security gate — auth, RBAC, validation, rate limits, connector hardening. */
export default {
  ...base,
  collectCoverage: false,
  testMatch: [
    // Prefer **/ globs — <rootDir>/../../.../security/** fails to expand on Windows
    '**/test/api-backend/security/*.test.js',
    '**/test/api-backend/rbac.test.js',
    '**/test/api-backend/input-validation.test.js',
    '**/test/api-backend/route-body-validation-2.test.js',
    '**/test/api-backend/suspension-gaps-893.test.js',
    '**/test/api-backend/session-revoke-892.test.js',
    '**/test/api-backend/route-body-validation-3.test.js',
    '**/test/api-backend/usage-event-body-validation.test.js',
    '**/test/api-backend/admin-body-validation.test.js',
    '**/test/api-backend/admin-body-validation-2.test.js',
    '**/test/api-backend/route-body-validation.test.js',
    '**/test/api-backend/cloud-connector.test.js',
    '**/test/api-backend/relay-device-owner-1155.test.js',
    '**/test/api-backend/webhook-rate-limiting.test.js',
    '**/test/api-backend/sandbox-service.test.js',
    // Regression tests added by the #846, #847 and #807 security fixes.
    // They existed on main but were never picked up by this gate.
    '**/test/api-backend/api-keys-routes-issue-846.test.js',
    '**/test/api-backend/auth-routes-issue-846.test.js',
    '**/test/api-backend/middleware/schema-validation.test.js',
    '**/test/api-backend/admin-transaction-client.test.js',
    '**/test/api-backend/auth-suspended-account.test.js',
    '**/test/api-backend/agent-events-webhook-secret.test.js',
    // #895: raw-body webhook HMAC and development-only dev bypass.
    '**/test/api-backend/agent-events-raw-hmac-895.test.js',
    '**/test/api-backend/dev-bypass-node-env-895.test.js',
    // Admin/owner checks on session cleanup, model catalogue, webhook test
    // events, rate-limit admin routes and the public database health check.
    '**/test/api-backend/admin-owner-checks.test.js',
    '**/test/api-backend/db-health-route.test.js',
    // Session, signing-key and key-comparison hardening.
    '**/test/api-backend/session-token-hardening-auth-service.test.js',
    '**/test/api-backend/session-token-hardening-routes.test.js',
    '**/test/api-backend/session-token-hardening-keys.test.js',
    // #1553: the row no longer carries a plaintext session_token; lookups
    // are by hash and /current mints a fresh token on every call.
    '**/test/api-backend/session-token-hash-1553.test.js',
    // #1515: the rate-limit summary carries operator telemetry and takes the
    // same admin gate as its three sibling routes.
    '**/test/api-backend/rate-limit-metrics-summary-auth.test.js',
    // Server-side personal data: log redaction, client-log bounds, account
    // hard delete coverage, masked emails in logs.
    '**/test/api-backend/request-log-redaction.test.js',
    '**/test/api-backend/client-logs-bounds.test.js',
    '**/test/api-backend/user-data-purge.test.js',
    '**/test/api-backend/mask-email-logs.test.js',
    // Follow-up for #1022: auth-service email masking and security_events
    // details (no user_id column; cleared on hard delete).
    '**/test/api-backend/security-event-details.test.js',
    // #1058: the Access subject column is users.access_subject (migration 029).
    '**/test/api-backend/access-subject-column-1058.test.js',
    '**/test/api-backend/auth-access-identity.test.js',
    // #1022: 90-day audit/security-event retention purge and self-service
    // account deletion (hard purge, explicit confirmation).
    '**/test/api-backend/retention-purge.test.js',
    '**/test/api-backend/account-deletion.test.js',
    // Sentry beforeSend removes credential headers, cookies and token
    // query params from server-side error reports.
    '**/test/api-backend/sentry-scrub.test.js',
    // #1122: read-only backup status, admin only, no paths or credentials.
    '**/test/api-backend/backup-status-1122.test.js',
    // #1122: backup status persists across restarts and records failures.
    '**/test/api-backend/backup-status-persistence-1122.test.js',
    // #1433: backup scheduler interval and cleanup purge (newest verified
    // must always be preserved; purge must still drop excess even when
    // every backup is past the retention period).
    '**/test/api-backend/backup-scheduler.test.js',
    '**/test/api-backend/backup-cleanup-preserve-verified.test.js',
    // #1433/#1442: the operator delete loads persisted state before deleting,
    // so a restarted backend can still DELETE a backup that exists on disk.
    '**/test/api-backend/backup-delete-cold-process-1433.test.js',
  ],
  testPathIgnorePatterns: [
    ...base.testPathIgnorePatterns,
    'user-isolation\\.test\\.js$',
  ],
};

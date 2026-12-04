# Backup and Recovery Quick Reference

## Quick Start

### 1. Initialize the Service

```javascript
import { getBackupRecoveryService } from './services/backup-recovery-service.js';

const backupService = getBackupRecoveryService({
  backupDir: './backups',
  retentionDays: 30,
  maxBackups: 10,
  compressionEnabled: true,
  verificationEnabled: true
});

await backupService.initialize();
```

### 2. Create a Backup

```javascript
const backup = await backupService.createFullBackup();
console.log(`Backup created: ${backup.backupId}`);
console.log(`Size: ${backup.size} bytes`);
console.log(`Checksum: ${backup.checksum}`);
```

### 3. Verify Backup Integrity

```javascript
const verification = await backupService.verifyBackup(backupId);
if (verification.verified) {
  console.log('Backup is valid');
}
```

### 4. Restore from Backup

```javascript
const recovery = await backupService.restoreFromBackup(backupId);
console.log(`Recovery completed in ${recovery.duration}ms`);
```

### 5. List All Backups

```javascript
const backups = await backupService.listBackups();
backups.forEach(backup => {
  console.log(`${backup.backupId}: ${backup.size} bytes`);
});
```

## API Endpoints

### Backup Status (read-only)

```
GET /backup-recovery/backup/status
Authorization: Bearer <admin-token>
```

Admin only, same auth and role middleware as the other backup routes, and
under the same global API rate limit. It reads stored metadata and checks that
the latest backup file still exists. It never creates, verifies, restores or
deletes anything. Response fields (under `status`):

- `lastSuccessfulBackup`: `backupId`, `type`, `completedAt`, `ageSeconds`,
  `sizeBytes`, `compressed`, or `null` when there is none.
- `lastVerification`: `result` (`passed`, `failed` or `not_run`), `at`, and a
  fixed `reason` code on failure (`checksum_mismatch`, `file_missing`,
  `empty_file`, `error`). It is the outcome of the last call to the verify
  endpoint for the latest backup.
- `backupFile`: `present`, `missing` or `not_checked`.
- `backupCount` and `retention` (`retentionDays`, `maxBackups`).
- `verificationMethod`: what verification checks (checksum, plus a non-empty
  file check when verification is enabled).
- `restoreReadiness`: `ready` is true only when a successful backup exists,
  its last verification passed and its file is present. Otherwise `reasons`
  lists `no_backup`, `not_verified`, `verification_failed` or `file_missing`.
  `restoreTested` is always `false` at runtime: the running service does not
  restore a dump into a scratch database (see "What is verified, and where").
- `instance`: `appVersion`, `environment` (`NODE_ENV`), `databaseReachable`
  (a `SELECT 1` on the existing pool, no new outbound call) and `services`.
- `lastAttempt`: `at`, `ok` and a fixed `reason` code (`dump_failed`,
  `timeout`, `tool_missing`, `storage_error`, `error`) for the last backup run,
  successful or failed, or `null` if none was recorded.
- `metadataSource`: `file`.

Persistence: backup records, verification results and the last attempt are
saved to `backup-metadata.json` in `BACKUP_DIR`, next to the backups (atomic
write via temp file and rename, same permissions as the backup directory), so
no new volume or migration is needed. On first use after a restart the file is
loaded and checked against the files on disk; a record whose backup file is
gone is kept and shown with `backupFile: missing`. A corrupt metadata file
gives an empty status and a log warning, not an error.

Limits today: the Dokploy backend compose file
(`config/docker/docker-compose.dokploy-backend.yml`) and `docker-compose.prod.yml`
set `BACKUP_DIR=/app/backups` and mount the named volume `pistisai_backups`
there, so the backups and this metadata file survive container recreation.
The volume is not copied off the host by the compose file: the operator must
configure a Dokploy Volume Backup (S3 destination, schedule, retention) on it
and run a restore test (see `docs/deployment/DOKPLOY.md`); neither is done or
verified by this repository. Other compose files (for example the local
development one) do not mount a volume for `BACKUP_DIR`. If the metadata file is lost or corrupt, backup files already on
disk are not rediscovered, and the next backup run starts a fresh record. Only
the reason code of a failed run is stored, not the error text. The response
contains no file paths, hosts, ports, database names or credentials. Network and host identity are not included; that needs
an owner decision on what may be shown.

### Create Backup

```
POST /backup-recovery/backup/create
Authorization: Bearer <admin-token>
```

### List Backups

```
GET /backup-recovery/backup/list
Authorization: Bearer <admin-token>
```

### Get Backup Info

```
GET /backup-recovery/backup/:backupId
Authorization: Bearer <admin-token>
```

### Verify Backup

```
POST /backup-recovery/backup/:backupId/verify
Authorization: Bearer <admin-token>
```

### Restore Backup

```
POST /backup-recovery/backup/:backupId/restore
Authorization: Bearer <admin-token>
Content-Type: application/json

{
  "confirmed": true
}
```

### Delete Backup

```
DELETE /backup-recovery/backup/:backupId
Authorization: Bearer <admin-token>
```

## Business-data backup vs agent backup

Pistisai has two separate backups. They protect different data, are run by
different people and use different restore flows.

| | Business-data backup | Agent backup |
| --- | --- | --- |
| What it covers | The server-side Postgres database, dumped with `pg_dump` by `BackupRecoveryService` (this document) | The agent's own state on one desktop: conversations, memories, personality and agent settings, in one encrypted file |
| Who runs it | An operator or admin, through the admin-only `/backup-recovery` endpoints | The user, on the desktop, from **Settings -> Storage -> Agent backup** |
| Where the copy lives | In `BACKUP_DIR` on the server (see "Limits today" above for what is and is not copied off the host) | In a file the user saves; protected by a passphrase only the user knows |
| Restore flow | Admin verify call, then admin restore call with `confirmed` in the body; runs `psql` against the configured database | **Restore agent from file** in the app: passphrase, format/version/checksum check, confirmation, then an in-place reload |
| Does not contain | Anything stored only on a user's device | Business data, server data, documents, secrets (API keys, tokens, passwords) |

Neither one restores the other. Restoring a server backup does not bring back
any agent state on a desktop, and restoring an agent backup does not bring back
any business data on the server. To recover both, run both restores.

What the business-data backup checks today, stated plainly:

- Verification is a SHA-256 checksum of the backup file plus a check that the
  file is not empty. It does not parse the dump and does not restore it.
- `restoreReadiness.restoreTested` is hard-coded to `false`. The running
  service does not run a trial restore into a scratch database, so a "ready"
  status means "a verified backup file exists", not "a restore has been proven
  to work on this deployment". Until an operator runs a restore test, do not
  treat the backup as restore-tested. Making this flag report a runtime restore
  drill would need an admin-only, opt-in drill into a scratch database; that is
  not built and needs an owner decision.
- Neither the status response nor the app shows an address (no IP, MAC, host
  name or port). This is an owner decision for the whole IT section.

## IT section in the app

The Admin Center has an **IT** tab (`lib/screens/admin/backups_tab.dart`) with
two cards. Both are read-only apart from the machine label.

- **Backups** (`lib/widgets/admin/backup_status_card.dart`): reads
  `GET /backup-recovery/backup/status` (admin-only, so a non-admin sees a
  "not allowed" message, and a request to a non-local host needs the Cloud
  services switch). The front door shows restore ready, last backup age and the
  last verification result; retention, app version, environment and the last
  attempt are behind "Show details". It never starts a backup, verification or
  restore. It says plainly that no trial restore has been run.
- **This machine** (`lib/widgets/admin/machine_info_card.dart`): a label the
  user chooses, the role ("Hub" on desktop builds; "Not available in this
  version" elsewhere) and the health of the local router (running, not running,
  or "Not available in this version" when the app cannot tell). The label is
  stored on this device only (`it_machine_label`, local preferences) and is
  never sent anywhere. A label that reads as an address is refused. Only this
  machine is shown; a view of the customer's other machines and the status of
  the relay are not built yet and depend on later hub work.

The agent backup is described in
[Local agent data export and deletion](../../user-guide/LOCAL_DATA_EXPORT_DELETION.md#agent-backup-agent-state-only).

## What is verified, and where

| Check | Where it runs | What it proves |
| --- | --- | --- |
| SHA-256 checksum and non-empty file | In the running service, `POST /backup-recovery/backup/:backupId/verify` | The file on disk is the file that was written. It does not parse the dump. |
| Dump, verify and restore round trip | CI only, workflow `.github/workflows/backup-restore-roundtrip.yml` (workflow "Backup restore round trip"), test `test/api-backend/backup-restore-roundtrip-1122.test.js` | The service code path works against a real PostgreSQL 17 server: `createFullBackup` (`pg_dump`, gzip), `verifyBackup` (SHA-256), then after the table is dropped `restoreFromBackup` (`psql`) brings the seeded row back. A tampered file is rejected by verification and cannot be restored. |
| Restore of this deployment's data | Nowhere yet | Nothing in the repository proves that the production backup restores. |

The CI job proves the code path, not the deployment. It uses a throwaway
database container with dummy job-local credentials and a scratch database that
the test creates and drops; it never touches a real database. It runs on pull
requests and on `main` when the backup service, the database pool, the test or
the workflow changes, and on manual dispatch. It is not part of the default
Jest runs because it needs PostgreSQL and the `pg_dump`/`psql` tools.

To run it locally against a throwaway PostgreSQL server (never a real database):

```bash
cd services/api-backend
RESTORE_ROUNDTRIP=1 DB_HOST=127.0.0.1 DB_PORT=5432 DB_USER=postgres \
  DB_PASSWORD=YOUR_LOCAL_PASSWORD npm run test:restore-roundtrip
```

The `pg_dump` and `psql` major version must match the server's (CI uses 17,
the version in `docker-compose.yml`). Without `RESTORE_ROUNDTRIP=1` the test
fails on purpose instead of being skipped.

## Retention policy — local volume, no host-surviving destination

**Status on 2026-12-02: no backup destination that survives the host exists.**
`BACKUP_DIR` is `/app/backups`, a named Docker volume on the same VPS as the
database. Losing the host loses the database and every "backup" with it.
Dokploy's own Volume Backups cannot run either: they require an S3 destination
and `GET /api/trpc/destination.all` returns `[]` on the production instance.
`config/destinations.json` exists since #1409, but it ships a placeholder S3
entry (`EXAMPLE_ACCESS_KEY`), not a configured destination.

The rule below is in force for the local volume. On a host-surviving
destination its effective date is the date the first backup verifies there — no
planned date is written in advance (owner decision, 2026-12-02).

### What the code does today

`services/api-backend/services/backup-recovery-service.js`:

- `BACKUP_RETENTION_DAYS` defaults to **30** (line 113-116), `MAX_BACKUPS` to
  **10**. The 90-day figure this policy is written against is not configured
  anywhere yet.
- `_cleanupOldBackups()` (line 1072) keeps the newest backups still inside the
  retention window, capped at `maxBackups`, **plus the newest verified backup
  whatever its age**, and deletes everything else.
- It runs from `createFullBackup()` (line 434) and on the scheduler
  (`scheduleBackups()`, line 284), started in `server.js:824`.
  `BACKUP_SCHEDULE_INTERVAL_MINUTES` defaults to **60**; `<= 0` disables it. An
  idle deployment therefore still backs up and purges unless that variable says
  not to.

### The last verified backup is undeletable

Closed by #1409: the keeper set always contains the newest verified backup, so
a purge can no longer leave zero verified backups. Pinned by
`test/api-backend/backup-cleanup-preserve-verified.test.js` and
`test/api-backend/backup-scheduler.test.js`.

### Verification procedure

Run against a backup before treating it as one:

1. `gzip -t <file>` — the archive decompresses.
2. Count `CREATE TABLE` and `COPY` statements — on 2026-12-02 the production
   dump had **83 and 83**.
3. `verifyBackup(<id>)` returns `{ verified: true }` — the SHA-256 matches the
   file on disk.
4. Record the checksum next to the backup id.

`verifyBackup` proves the file is intact; it does not prove the dump restores.
Restoring is the round trip described above, and on this deployment it has
never been done.

### Responsible party

Zoid runs the verification and records the result. Christopher approves the
destination and the retention numbers, and reviews them at each release.

## Configuration

### Environment Variables

```bash
# Backup storage
BACKUP_DIR=./backups

# Retention policy
BACKUP_RETENTION_DAYS=30
MAX_BACKUPS=10

# Database connection
DB_HOST=localhost
DB_PORT=5432
DB_NAME=Pistisai
DB_USER=postgres
DB_PASSWORD=password
DB_SSL=false
```

### Service Options

```javascript
{
  backupDir: string,              // Directory for backup files
  retentionDays: number,          // Days to keep backups
  maxBackups: number,             // Maximum number of backups
  compressionEnabled: boolean,    // Enable gzip compression
  verificationEnabled: boolean    // Enable integrity verification
}
```

## Backup Status Codes

- `pending` - Backup is queued
- `in_progress` - Backup is being created
- `completed` - Backup completed successfully
- `failed` - Backup failed
- `verified` - Backup verified and ready for restoration

## Recovery Status Codes

- `pending` - Recovery is queued
- `in_progress` - Recovery is in progress
- `completed` - Recovery completed successfully
- `failed` - Recovery failed
- `verified` - Recovery verified

## Error Handling

### Common Errors

```javascript
// Backup not found
Error: Backup not found: backup_123

// Backup file missing
Error: Backup file not found: /path/to/backup.sql

// Checksum mismatch
Error: Backup checksum mismatch - file may be corrupted

// Backup not verified
Error: Backup must be verified before restoration
```

## Testing

### Run Unit Tests

```bash
npm test -- backup-recovery.test.js
```

### Run Integration Tests

```bash
npm test -- backup-recovery-integration.test.js
```

## Performance Tips

1. **Schedule Backups**: Create backups during low-traffic periods
2. **Compression**: Enable compression for large databases
3. **Retention**: Adjust retention policy based on storage capacity
4. **Verification**: Verify backups regularly to catch corruption early
5. **Monitoring**: Monitor backup creation time and size

## Troubleshooting

### Backup Creation Fails

1. Check database connectivity
2. Verify `pg_dump` is installed
3. Check backup directory permissions
4. Review logs for detailed error messages

### Verification Fails

1. Check backup file integrity
2. Verify checksum calculation
3. Ensure backup file is not corrupted
4. Check file permissions

### Restoration Fails

1. Verify backup is verified before restoration
2. Check database connectivity
3. Verify `psql` is installed
4. Ensure target database exists
5. Check database permissions

## Best Practices

1. **Regular Backups**: Create backups on a regular schedule
2. **Verify Backups**: Always verify backups before relying on them
3. **Test Restoration**: Periodically test restoration procedures
4. **Monitor Storage**: Monitor backup storage usage
5. **Secure Backups**: Store backups in a secure location
6. **Encrypt Backups**: Consider encrypting backups at rest
7. **Replicate Backups**: Replicate backups to multiple locations
8. **Document Procedures**: Document backup and recovery procedures

## Monitoring

### Key Metrics

- Backup creation time
- Backup file size
- Verification time
- Recovery time
- Backup success rate
- Storage usage

### Logging

All backup operations are logged with:

- Correlation IDs for request tracing
- Timestamps for audit trails
- Error details for troubleshooting
- Performance metrics for optimization

## Support

For issues or questions:

1. Check the implementation documentation
2. Review test cases for usage examples
3. Check logs for error details
4. Contact the development team

/**
 * Database Backup and Recovery Service
 *
 * Provides utilities for creating database backups, verifying backup integrity,
 * and recovering from backups. Supports both full and incremental backups.
 *
 * Requirements: 9.6 (Database backup and recovery procedures)
 */

import { execFile, spawn } from 'child_process';
import { promisify } from 'util';
import fs from 'fs';
import path from 'path';
import crypto from 'crypto';
import zlib from 'zlib';
import logger from '../logger.js';
import { getClient } from '../database/db-pool.js';
import { getDestinationService } from './destination-service.js';

const execFileAsync = promisify(execFile);
const fsPromises = fs.promises;

/**
 * Backup types
 */
export const BackupType = {
  FULL: 'full',
  INCREMENTAL: 'incremental',
  DIFFERENTIAL: 'differential',
};

/**
 * Backup status enum
 */
export const BackupStatus = {
  PENDING: 'pending',
  IN_PROGRESS: 'in_progress',
  COMPLETED: 'completed',
  FAILED: 'failed',
  VERIFIED: 'verified',
};

/**
 * Recovery status enum
 */
export const RecoveryStatus = {
  PENDING: 'pending',
  IN_PROGRESS: 'in_progress',
  COMPLETED: 'completed',
  FAILED: 'failed',
  VERIFIED: 'verified',
};

/**
 * Map a verification error to a fixed code that is safe to expose.
 * @param {Error} error
 * @returns {string}
 */
function classifyVerificationFailure(error) {
  const message = String(error?.message || '');
  if (message.startsWith('Backup file not found')) {
return 'file_missing';
}
  if (message.includes('checksum mismatch')) {
return 'checksum_mismatch';
}
  if (message.includes('empty')) {
return 'empty_file';
}
  return 'error';
}

/**
 * Map a backup run error to a fixed code that is safe to expose.
 * @param {Error} error
 * @returns {string}
 */
function classifyBackupFailure(error) {
  const code = String(error?.code || '');
  const message = String(error?.message || '');
  if (code === 'ENOENT' && String(error?.syscall || '').startsWith('spawn')) {
    return 'tool_missing';
  }
  if (['ENOSPC', 'EACCES', 'EPERM', 'EROFS', 'EDQUOT'].includes(code)) {
    return 'storage_error';
  }
  if (message.includes('timed out')) {
    return 'timeout';
  }
  if (message.includes('exited with code')) {
    return 'dump_failed';
  }
  return 'error';
}

const METADATA_FILE = 'backup-metadata.json';
const METADATA_VERSION = 1;

// Retention / limit units.
// `retentionDays` and `maxBackups` are the only public knobs for the cleanup
// policy; the millisecond and per-second conversions are defined here so the
// service and the tests both compute against the same constants. Exporting
// `MS_PER_DAY` lets the tests build "n days ago" dates without re-deriving
// the conversion inline.
export const MS_PER_DAY = 24 * 60 * 60 * 1000;

/**
 * Backup and Recovery Service
 */
export class BackupRecoveryService {
  constructor(options = {}) {
    this.backupDir = options.backupDir || process.env.BACKUP_DIR || './backups';
    this.retentionDays =
      options.retentionDays ||
      parseInt(process.env.BACKUP_RETENTION_DAYS || '30', 10);
    this.maxBackups =
      options.maxBackups || parseInt(process.env.MAX_BACKUPS || '10', 10);
    this.compressionEnabled = options.compressionEnabled !== false;
    this.verificationEnabled = options.verificationEnabled !== false;
    this.backupMetadata = new Map();
    // Outcome of the last backup run (success or failure); persisted.
    this.lastAttempt = null;
    this._metadataLoaded = false;
    this._persistQueue = Promise.resolve();
  }

  /**
   * Path of the metadata file. It sits next to the backups, so it follows the
   * same volume and the same directory permissions as the backup files.
   * @private
   */
  _metadataPath() {
    return path.join(this.backupDir, METADATA_FILE);
  }

  /**
   * Load persisted metadata once and reconcile it with the files on disk.
   * A missing or corrupt metadata file gives an empty state and a warning;
   * it never throws. A record whose backup file is gone is kept and flagged
   * (`fileMissing`), never dropped silently.
   * @private
   */
  async _ensureLoaded() {
    if (this._metadataLoaded) {
      return;
    }
    this._metadataLoaded = true;

    let raw;
    try {
      raw = await fsPromises.readFile(this._metadataPath(), 'utf8');
    } catch (error) {
      if (error.code !== 'ENOENT') {
        logger.warn('⚠️ [BackupRecovery] Could not read backup metadata file', {
          code: error.code,
        });
      }
      return;
    }

    let data;
    try {
      data = JSON.parse(raw);
      if (
        !data ||
        typeof data !== 'object' ||
        !Array.isArray(data.backups)
      ) {
        throw new Error('unexpected shape');
      }
    } catch {
      logger.warn(
        '⚠️ [BackupRecovery] Backup metadata file is corrupt; starting with empty status',
      );
      return;
    }

    for (const record of data.backups) {
      if (
        !record ||
        typeof record.backupId !== 'string' ||
        typeof record.filePath !== 'string' ||
        typeof record.startTime !== 'string' ||
        this.backupMetadata.has(record.backupId)
      ) {
        continue;
      }
      try {
        await fsPromises.access(record.filePath);
        record.fileMissing = false;
      } catch {
        record.fileMissing = true;
        logger.warn('⚠️ [BackupRecovery] Backup file listed in metadata is missing', {
          backupId: record.backupId,
        });
      }
      this.backupMetadata.set(record.backupId, record);
    }

    const la = data.lastAttempt;
    if (
      !this.lastAttempt &&
      la &&
      typeof la.at === 'string' &&
      typeof la.ok === 'boolean'
    ) {
      this.lastAttempt = {
        at: la.at,
        ok: la.ok,
        reason: typeof la.reason === 'string' ? la.reason : null,
      };
    }
  }

  /**
   * Persist metadata atomically (temp file + rename) with the permissions of
   * the backup directory. Failure is logged and never breaks a backup run.
   * @private
   */
  _persist() {
    // Serialized: each write runs after the previous one and saves the
    // in-memory state as it is at that moment, so overlapping callers cannot
    // interleave writes or leave a half-written file.
    this._persistQueue = this._persistQueue.then(() => this._doPersist());
    return this._persistQueue;
  }

  /** @private */
  async _doPersist() {
    const target = this._metadataPath();
    const tmp = `${target}.${process.pid}.${crypto.randomBytes(6).toString('hex')}.tmp`;
    try {
      const dirStat = await fsPromises.stat(this.backupDir);
      const mode = dirStat.mode & 0o666;
      const payload = {
        version: METADATA_VERSION,
        savedAt: new Date().toISOString(),
        lastAttempt: this.lastAttempt,
        backups: Array.from(this.backupMetadata.values()),
      };
      await fsPromises.writeFile(tmp, JSON.stringify(payload), { mode });
      await fsPromises.chmod(tmp, mode);
      await fsPromises.rename(tmp, target);
    } catch (error) {
      logger.warn('⚠️ [BackupRecovery] Could not persist backup metadata', {
        code: error.code,
      });
      try {
        await fsPromises.unlink(tmp);
      } catch {
        // ignore
      }
    }
  }

  /**
   * Initialize backup directory
   * @returns {Promise<void>}
   */
  async initialize() {
    try {
      // Create backup directory if it doesn't exist
      await fsPromises.mkdir(this.backupDir, { recursive: true });

      logger.info('✅ [BackupRecovery] Backup directory initialized', {
        backupDir: this.backupDir,
      });
    } catch (error) {
      logger.error(
        '🔴 [BackupRecovery] Failed to initialize backup directory',
        {
          error: error.message,
        },
      );
      throw error;
    }
  }

  /**
   * Schedule periodic backups
   * @param {number} intervalMinutes - Backup interval in minutes
   * @returns {Promise<void>}
   */
  async scheduleBackups(intervalMinutes = 60) {
    // Clear any existing scheduled backup interval
    if (this._backupInterval) {
      clearInterval(this._backupInterval);
    }

    // Set up new backup interval. `intervalMinutes` is in minutes, so the
    // raw interval stays in ms here. We do NOT clamp to a minimum: callers
    // that pass very small values get very small intervals (the scheduler
    // is for testing as well as production). Tests that want to wait
    // short real time should use `jest.useFakeTimers()`.
    this._backupInterval = setInterval(async () => {
      try {
        logger.info('🕒 [BackupRecovery] Starting scheduled backup');
        await this.createFullBackup();
        logger.info('✅ [BackupRecovery] Scheduled backup completed successfully');
      } catch (error) {
        logger.error('🔴 [BackupRecovery] Scheduled backup failed', {
          error: error.message,
        });
      }
    }, intervalMinutes * 60 * 1000);

    logger.info('📅 [BackupRecovery] Backup scheduler started', {
      intervalMinutes,
    });
  }

  /**
   * Stop scheduled backups
   * @returns {void}
   */
  stopScheduledBackups() {
    if (this._backupInterval) {
      clearInterval(this._backupInterval);
      this._backupInterval = null;
      logger.info('⏹️ [BackupRecovery] Backup scheduler stopped');
    }
  }

  /**
   * Create a full database backup
   * @param {Object} options - Backup options
   * @returns {Promise<Object>} Backup metadata
   */
  async createFullBackup(_options = {}) {
    await this._ensureLoaded();
    const backupId = this._generateBackupId();
    const timestamp = new Date().toISOString();

    const backupMetadata = {
      backupId,
      type: BackupType.FULL,
      status: BackupStatus.IN_PROGRESS,
      startTime: timestamp,
      endTime: null,
      duration: null,
      size: null,
      checksum: null,
      verified: false,
      error: null,
      database: process.env.DB_NAME || 'Pistisai',
      host: process.env.DB_HOST || 'localhost',
      port: process.env.DB_PORT || '5432',
    };

    try {
      logger.info('🔵 [BackupRecovery] Starting full database backup', {
        backupId,
        database: backupMetadata.database,
      });

      const backupFile = path.join(
        this.backupDir,
        `backup_${backupId}_full.sql${this.compressionEnabled ? '.gz' : ''}`,
      );

      const startTime = Date.now();

      // Execute pg_dump (no shell, no injection)
      const host = process.env.DB_HOST || 'localhost';
      const port = process.env.DB_PORT || '5432';
      const database = process.env.DB_NAME || 'Pistisai';
      const user = process.env.DB_USER;

      const dumpArgs = [
        '-h', host,
        '-p', port,
        '-U', user,
        '-d', database,
      ];

      if (this.compressionEnabled) {
        // Use spawn + zlib for streaming compression (no shell, no injection)
        await this._spawnWithCompression('pg_dump', dumpArgs, backupFile);
      } else {
        // Uncompressed: use execFile with -f flag
        await execFileAsync('pg_dump', [...dumpArgs, '-f', backupFile], {
          env: { ...process.env, PGPASSWORD: process.env.DB_PASSWORD || '' },
          timeout: 300000, // 5 min timeout
        });
      }

      const endTime = Date.now();
      const duration = endTime - startTime;

      // Get backup file size
      const stats = await fsPromises.stat(backupFile);
      const size = stats.size;

      // Calculate checksum
      const checksum = await this._calculateChecksum(backupFile);

      backupMetadata.endTime = new Date().toISOString();
      backupMetadata.duration = duration;
      backupMetadata.size = size;
      backupMetadata.checksum = checksum;
      backupMetadata.status = BackupStatus.COMPLETED;
      backupMetadata.filePath = backupFile;

      // Store metadata
      this.backupMetadata.set(backupId, backupMetadata);
      this.lastAttempt = {
        at: backupMetadata.endTime,
        ok: true,
        reason: null,
      };
      await this._persist();

      logger.info('✅ [BackupRecovery] Full backup completed successfully', {
        backupId,
        size: `${(size / 1024 / 1024).toFixed(2)} MB`,
        duration: `${duration}ms`,
        checksum,
      });

      // Copy backup to destinations
      const destinationService = getDestinationService();
      if (destinationService) {
        try {
          await destinationService.copyToDestinations(backupFile, backupId);
        } catch (copyError) {
          logger.warn('⚠️ [BackupRecovery] Failed to copy backup to destinations', {
            backupId,
            error: copyError.message,
          });
        }
      }

      // Cleanup old backups
      await this._cleanupOldBackups();

      return backupMetadata;
    } catch (error) {
      backupMetadata.status = BackupStatus.FAILED;
      backupMetadata.error = error.message;
      backupMetadata.endTime = new Date().toISOString();

      // Reason is a fixed code, never the error text (paths, connection data).
      this.lastAttempt = {
        at: backupMetadata.endTime,
        ok: false,
        reason: classifyBackupFailure(error),
      };
      await this._persist();

      logger.error('🔴 [BackupRecovery] Full backup failed', {
        backupId,
        error: error.message,
      });

      throw error;
    }
  }

  /**
   * Verify backup integrity
   * @param {string} backupId - Backup ID
   * @returns {Promise<Object>} Verification result
   */
  async verifyBackup(backupId) {
    let metadata;
    try {
      await this._ensureLoaded();
      metadata = this.backupMetadata.get(backupId);

      if (!metadata) {
        throw new Error(`Backup not found: ${backupId}`);
      }

      logger.info('🔵 [BackupRecovery] Starting backup verification', {
        backupId,
      });

      const backupFile = metadata.filePath;

      // Check if file exists
      try {
        await fsPromises.access(backupFile);
      } catch {
        throw new Error(`Backup file not found: ${backupFile}`);
      }

      // Verify checksum
      const currentChecksum = await this._calculateChecksum(backupFile);

      if (currentChecksum !== metadata.checksum) {
        throw new Error('Backup checksum mismatch - file may be corrupted');
      }

      // Verify backup can be restored (dry run)
      if (this.verificationEnabled) {
        await this._verifyBackupIntegrity(backupFile);
      }

      metadata.verified = true;
      metadata.status = BackupStatus.VERIFIED;
      // Recorded so the read-only status can report the last outcome.
      metadata.lastVerification = {
        ok: true,
        at: new Date().toISOString(),
        reason: null,
      };
      await this._persist();

      logger.info('✅ [BackupRecovery] Backup verification completed', {
        backupId,
        checksum: currentChecksum,
      });

      return {
        backupId,
        verified: true,
        checksum: currentChecksum,
        timestamp: new Date().toISOString(),
      };
    } catch (error) {
      if (metadata) {
        // Reason is a fixed code, never the error text (which has a path).
        metadata.lastVerification = {
          ok: false,
          at: new Date().toISOString(),
          reason: classifyVerificationFailure(error),
        };
        await this._persist();
      }

      logger.error('🔴 [BackupRecovery] Backup verification failed', {
        backupId,
        error: error.message,
      });

      throw error;
    }
  }

  /**
   * Read-only backup status. Reads the stored metadata and checks that the
   * latest backup file still exists. It never creates, verifies, restores or
   * deletes anything, and it never returns file paths or connection details.
   * @param {Object} [options]
   * @param {number} [options.now] - Current time in ms (for tests)
   * @returns {Promise<Object>} Status summary
   */
  async getStatus({ now = Date.now() } = {}) {
    await this._ensureLoaded();
    const all = Array.from(this.backupMetadata.values()).sort(
      (a, b) => new Date(b.startTime) - new Date(a.startTime),
    );
    const successful = all.filter(
      (b) =>
        b.status === BackupStatus.COMPLETED ||
        b.status === BackupStatus.VERIFIED,
    );
    const latest = successful[0] || null;

    let lastSuccessfulBackup = null;
    let verification = { result: 'not_run', at: null, reason: null };
    let fileCheck = 'not_checked';

    if (latest) {
      const completedAt = latest.endTime || latest.startTime;
      lastSuccessfulBackup = {
        backupId: latest.backupId,
        type: latest.type,
        completedAt,
        ageSeconds: Math.max(
          0,
          Math.floor((now - new Date(completedAt).getTime()) / 1000),
        ),
        sizeBytes: latest.size ?? null,
        compressed:
          typeof latest.filePath === 'string' && latest.filePath.endsWith('.gz'),
      };

      const lv = latest.lastVerification;
      if (lv) {
        verification = {
          result: lv.ok ? 'passed' : 'failed',
          at: lv.at,
          reason: lv.reason || null,
        };
      }

      try {
        await fsPromises.access(latest.filePath);
        fileCheck = 'present';
      } catch {
        fileCheck = 'missing';
      }
    }

    const reasons = [];
    if (!latest) {
      reasons.push('no_backup');
    } else {
      if (verification.result === 'not_run') {
reasons.push('not_verified');
}
      if (verification.result === 'failed') {
reasons.push('verification_failed');
}
      if (fileCheck === 'missing') {
reasons.push('file_missing');
}
    }

    return {
      lastSuccessfulBackup,
      lastVerification: verification,
      backupFile: fileCheck,
      backupCount: successful.length,
      retention: {
        retentionDays: this.retentionDays,
        maxBackups: this.maxBackups,
      },
      verificationMethod: this.verificationEnabled
        ? 'checksum_and_non_empty_file'
        : 'checksum',
      restoreReadiness: {
        ready: reasons.length === 0,
        reasons,
        // Always false at runtime: nothing in the running service restores a
        // dump into a scratch database. The code path (dump, verify, restore)
        // is proven in CI by test/api-backend/backup-restore-roundtrip-1122.test.js
        // against a throwaway Postgres; that says nothing about this deployment.
        restoreTested: false,
      },
      // Outcome of the last backup run; null if none was recorded.
      lastAttempt: this.lastAttempt
        ? {
            at: this.lastAttempt.at,
            ok: this.lastAttempt.ok,
            reason: this.lastAttempt.reason || null,
          }
        : null,
      // Records are saved to a metadata file next to the backups.
      metadataSource: 'file',
    };
  }

  /**
   * Restore database from backup
   * @param {string} backupId - Backup ID
   * @param {Object} options - Restore options
   * @returns {Promise<Object>} Recovery metadata
   */
  async restoreFromBackup(backupId, options = {}) {
    const recoveryId = this._generateRecoveryId();
    const timestamp = new Date().toISOString();

    const recoveryMetadata = {
      recoveryId,
      backupId,
      status: RecoveryStatus.IN_PROGRESS,
      startTime: timestamp,
      endTime: null,
      duration: null,
      error: null,
      database: process.env.DB_NAME || 'Pistisai',
      pointInTime: options.pointInTime || null,
    };

    const client = await getClient();

    try {
      await this._ensureLoaded();
      const metadata = this.backupMetadata.get(backupId);

      if (!metadata) {
        throw new Error(`Backup not found: ${backupId}`);
      }

      if (!metadata.verified) {
        throw new Error('Backup must be verified before restoration');
      }

      logger.info('🔵 [BackupRecovery] Starting database restoration', {
        recoveryId,
        backupId,
        database: recoveryMetadata.database,
      });

      const backupFile = metadata.filePath;
      const startTime = Date.now();

      // Verify backup file exists
      try {
        await fsPromises.access(backupFile);
      } catch {
        throw new Error(`Backup file not found: ${backupFile}`);
      }

      // Execute restore using execFile (no shell, no injection)
      const host = process.env.DB_HOST || 'localhost';
      const port = process.env.DB_PORT || '5432';
      const database = process.env.DB_NAME || 'Pistisai';
      const user = process.env.DB_USER;

      const restoreArgs = [
        '-h', host,
        '-p', port,
        '-U', user,
        '-d', database,
      ];

      // Check if backup is compressed
      const isCompressed = backupFile.endsWith('.gz');

      if (isCompressed) {
        // Use spawn + gunzip stream to psql stdin (no shell, no injection)
        await this._spawnRestoreWithDecompression(backupFile, restoreArgs);
      } else {
        // Uncompressed: use execFile with -f flag
        await execFileAsync('psql', [...restoreArgs, '-f', backupFile], {
          env: { ...process.env, PGPASSWORD: process.env.DB_PASSWORD || '' },
          timeout: 300000,
        });
      }

      const endTime = Date.now();
      const duration = endTime - startTime;

      recoveryMetadata.endTime = new Date().toISOString();
      recoveryMetadata.duration = duration;
      recoveryMetadata.status = RecoveryStatus.COMPLETED;

      logger.info('✅ [BackupRecovery] Database restoration completed', {
        recoveryId,
        backupId,
        duration: `${duration}ms`,
      });

      return recoveryMetadata;
    } catch (error) {
      recoveryMetadata.status = RecoveryStatus.FAILED;
      recoveryMetadata.error = error.message;
      recoveryMetadata.endTime = new Date().toISOString();

      logger.error('🔴 [BackupRecovery] Database restoration failed', {
        recoveryId,
        backupId,
        error: error.message,
      });

      throw error;
    } finally {
      client.release();
    }
  }

  /**
   * List all available backups
   * @returns {Promise<Array>} Array of backup metadata
   */
  async listBackups() {
    try {
      await this._ensureLoaded();
      const backups = Array.from(this.backupMetadata.values()).sort(
        (a, b) => new Date(b.startTime) - new Date(a.startTime),
      );

      logger.debug('📋 [BackupRecovery] Listing backups', {
        count: backups.length,
      });

      return backups;
    } catch (error) {
      logger.error('🔴 [BackupRecovery] Failed to list backups', {
        error: error.message,
      });

      throw error;
    }
  }

  /**
   * Get backup metadata
   * @param {string} backupId - Backup ID
   * @returns {Promise<Object>} Backup metadata
   */
  async getBackupMetadata(backupId) {
    await this._ensureLoaded();
    const metadata = this.backupMetadata.get(backupId);

    if (!metadata) {
      throw new Error(`Backup not found: ${backupId}`);
    }

    return metadata;
  }

  /**
   * Delete a backup.
   *
   * Operates on the in-memory metadata map only — we deliberately do NOT
   * call `_ensureLoaded` here. Loading the on-disk state mid-operation
   * would resurrect records the caller had already discarded, and would
   * let a stale disk file override the caller's intent. #1433 exposes
   * that footgun: a cleanup that calls `deleteBackup` would otherwise
   * pull in the previous test's persisted state and "preserve" a
   * backup the test had already forgotten about.
   *
   * @param {string} backupId - Backup ID
   * @returns {Promise<void>}
   */
  async deleteBackup(backupId) {
    try {
      const metadata = this.backupMetadata.get(backupId);

      if (!metadata) {
        throw new Error(`Backup not found: ${backupId}`);
      }

      const backupFile = metadata.filePath;

      // Delete backup file
      try {
        await fsPromises.unlink(backupFile);
      } catch (error) {
        logger.warn('⚠️ [BackupRecovery] Failed to delete backup file', {
          backupId,
          error: error.message,
        });
      }

      // Remove metadata
      this.backupMetadata.delete(backupId);
      await this._persist();

      logger.info('✅ [BackupRecovery] Backup deleted', {
        backupId,
      });
    } catch (error) {
      logger.error('🔴 [BackupRecovery] Failed to delete backup', {
        backupId,
        error: error.message,
      });

      throw error;
    }
  }

  /**
   * Delete a backup that may exist only on disk.
   *
   * `deleteBackup` above deliberately works on the in-memory map and does not
   * load persisted metadata (see its comment and #1433). That is right for the
   * cleanup loop, which must not resurrect records it already decided to drop,
   * but it leaves an operator-facing delete broken on a cold process: the
   * singleton is constructed once at startup with an empty map, so
   * `DELETE /backup/:backupId` answered "Backup not found" for every backup on
   * disk until some other request happened to load the state.
   *
   * This entry point loads the persisted state first, then deletes. The HTTP
   * route uses it; in-process callers that already hold the state (cleanup)
   * keep calling `deleteBackup`.
   *
   * @param {string} backupId - Backup ID
   * @returns {Promise<void>}
   */
  async deletePersistedBackup(backupId) {
    await this._ensureLoaded();
    await this.deleteBackup(backupId);
  }

  /**
   * Spawn a command and stream its stdout through zlib gzip to a file
   * @private
   * @param {string} command - Command to spawn
   * @param {string[]} args - Command arguments
   * @param {string} outputFile - Output file path
   * @returns {Promise<void>}
   */
  async _spawnWithCompression(command, args, outputFile) {
    return new Promise((resolve, reject) => {
      const child = spawn(command, args, {
        env: { ...process.env, PGPASSWORD: process.env.DB_PASSWORD || '' },
      });

      const gzip = zlib.createGzip();
      const output = fs.createWriteStream(outputFile);

      const cleanup = (error) => {
        try {
          output.end();
        } catch {
          // ignore
        }
        try {
          gzip.destroy();
        } catch {
          // ignore
        }
        try {
          child.kill();
        } catch {
          // ignore
        }
        if (error) {
          reject(error);
        }
      };

      child.on('error', cleanup);
      gzip.on('error', cleanup);
      output.on('error', cleanup);

      child.stdout.pipe(gzip).pipe(output);

      output.on('finish', () => {
        if (child.exitCode !== 0 && child.exitCode !== null) {
          reject(new Error(`${command} exited with code ${child.exitCode}`));
        } else {
          resolve();
        }
      });

      child.on('exit', (code) => {
        if (code !== 0) {
          cleanup(new Error(`${command} exited with code ${code}`));
        }
      });

      // Timeout safeguard
      const timeout = setTimeout(() => {
        cleanup(new Error(`${command} timed out after 300s`));
      }, 300000);

      output.on('finish', () => clearTimeout(timeout));
    });
  }

  /**
   * Spawn psql and pipe a file (optionally gunzipped) to its stdin
   * @private
   * @param {string} backupFile - Backup file path (may be .gz)
   * @param {string[]} args - psql arguments
   * @returns {Promise<void>}
   */
  async _spawnRestoreWithDecompression(backupFile, args) {
    return new Promise((resolve, reject) => {
      const isCompressed = backupFile.endsWith('.gz');
      const child = spawn('psql', args, {
        env: { ...process.env, PGPASSWORD: process.env.DB_PASSWORD || '' },
      });

      const input = fs.createReadStream(backupFile);
      const gunzip = isCompressed ? zlib.createGunzip() : null;

      const cleanup = (error) => {
        try {
          input.destroy();
        } catch {
          // ignore
        }
        if (gunzip) {
          try {
            gunzip.destroy();
          } catch {
            // ignore
          }
        }
        try {
          child.kill();
        } catch {
          // ignore
        }
        if (error) {
          reject(error);
        }
      };

      child.on('error', cleanup);
      input.on('error', cleanup);
      if (gunzip) {
        gunzip.on('error', cleanup);
      }

      if (isCompressed) {
        input.pipe(gunzip).pipe(child.stdin);
      } else {
        input.pipe(child.stdin);
      }

      child.on('exit', (code) => {
        if (code !== 0) {
          reject(new Error(`psql exited with code ${code}`));
        } else {
          resolve();
        }
      });

      // Timeout safeguard
      const timeout = setTimeout(() => {
        cleanup(new Error(`psql restore timed out after 300s`));
      }, 300000);

      child.on('exit', () => clearTimeout(timeout));
    });
  }

  /**
   * Calculate file checksum
   * @private
   * @param {string} filePath - File path
   * @returns {Promise<string>} SHA256 checksum
   */
  async _calculateChecksum(filePath) {
    return new Promise((resolve, reject) => {
      const hash = crypto.createHash('sha256');
      const stream = fs.createReadStream(filePath);

      stream.on('data', (data) => {
        hash.update(data);
      });

      stream.on('end', () => {
        resolve(hash.digest('hex'));
      });

      stream.on('error', reject);
    });
  }

  /**
   * Verify backup integrity by attempting to restore to temporary database
   * @private
   * @param {string} backupFile - Backup file path
   * @returns {Promise<void>}
   */
  async _verifyBackupIntegrity(backupFile) {
    try {
      // For now, just verify the file can be read
      const stats = await fsPromises.stat(backupFile);

      if (stats.size === 0) {
        throw new Error('Backup file is empty');
      }

      logger.debug('✅ [BackupRecovery] Backup integrity verified', {
        size: stats.size,
      });
    } catch (error) {
      logger.error('🔴 [BackupRecovery] Backup integrity verification failed', {
        error: error.message,
      });

      throw error;
    }
  }

  /**
   * Cleanup old backups.
   *
   * Policy (per #1409, owner decision 2026-12-03):
   *  - Retention is a promise: nothing older than `retentionDays` survives,
   *    with exactly one exception.
   *  - The newest VERIFIED backup is mandatory and is never deleted, even
   *    when it is itself older than the retention period — that is the only
   *    way a user is never left with zero backups.
   *  - Inside the retention window we keep at most `maxBackups`, newest first.
   *    `maxBackups` caps what survives within retention; it never extends a
   *    backup's life past the retention the user set.
   *
   * @private
   * @returns {Promise<void>}
   */
  async _cleanupOldBackups() {
    try {
      const backups = Array.from(this.backupMetadata.values()).sort(
        (a, b) => new Date(b.startTime) - new Date(a.startTime),
      );

      // Find the newest verified backup (mandatory keeper).
      const verifiedBackups = backups.filter(
        (backup) => backup.verified === true,
      );
      const newestVerified =
        verifiedBackups.length > 0 ? verifiedBackups[0] : null;

      // Keepers: the newest backups still inside the retention window, capped
      // at `maxBackups`, plus the newest verified one whatever its age.
      // Nothing else survives — retention is a promise, not a preference.
      const now = Date.now();
      const retentionMs = this.retentionDays * MS_PER_DAY;
      const toKeep = new Set();
      for (const backup of backups) {
        if (toKeep.size >= this.maxBackups) {
          break;
        }
        if (now - new Date(backup.startTime).getTime() <= retentionMs) {
          toKeep.add(backup.backupId);
        }
      }
      if (newestVerified) {
        toKeep.add(newestVerified.backupId);
      }

      // Delete everything not in the keeper set.
      for (const backup of backups) {
        if (!toKeep.has(backup.backupId)) {
          await this.deleteBackup(backup.backupId);
        }
      }

      logger.debug('🧹 [BackupRecovery] Cleanup completed', {
        retentionDays: this.retentionDays,
        maxBackups: this.maxBackups,
        remainingBackups: this.backupMetadata.size,
      });
    } catch (error) {
      logger.error('🔴 [BackupRecovery] Cleanup failed', {
        error: error.message,
      });
    }
  }

  /**
   * Generate unique backup ID
   * @private
   * @returns {string} Backup ID
   */
  _generateBackupId() {
    return `backup_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
  }

  /**
   * Generate unique recovery ID
   * @private
   * @returns {string} Recovery ID
   */
  _generateRecoveryId() {
    return `recovery_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
  }
}

// Create singleton instance
let backupRecoveryService = null;

/**
 * Get or create backup recovery service instance
 * @param {Object} options - Service options
 * @returns {BackupRecoveryService} Service instance
 */
export function getBackupRecoveryService(options = {}) {
  if (!backupRecoveryService) {
    backupRecoveryService = new BackupRecoveryService(options);
  }

  return backupRecoveryService;
}

/**
 * Reset the singleton instance (for testing).
 *
 * Tests reset between cases to avoid leaking `backupMetadata` between
 * runs. Callers must also clean the on-disk metadata file under
 * `backupDir`; this helper only forgets the in-process reference.
 */
export function resetBackupRecoveryService() {
  backupRecoveryService = null;
}

// Export default
export default {
  BackupRecoveryService,
  getBackupRecoveryService,
  resetBackupRecoveryService,
  BackupType,
  BackupStatus,
  RecoveryStatus,
};

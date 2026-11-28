import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../../di/locator.dart' as di;
import '../../l10n/app_localizations.dart';
import '../../models/backup_status.dart';
import '../../services/backup_status_service.dart';

/// Read-only backup status for the Admin Center (#1122).
///
/// The front door shows three facts: restore ready, last backup age and the
/// last verification result. Everything else is behind "Show details". The
/// only control that does anything is refresh; nothing here starts a backup,
/// a verification or a restore.
class BackupStatusCard extends StatefulWidget {
  const BackupStatusCard({super.key});

  @override
  State<BackupStatusCard> createState() => _BackupStatusCardState();
}

class _BackupStatusCardState extends State<BackupStatusCard> {
  BackupStatusResult? _result;
  bool _loading = false;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    final result = await di.serviceLocator.get<BackupStatusService>().fetch();
    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Card(
      child: Padding(
        padding: EdgeInsets.all(AppTheme.spacingL),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.adminBackupsTitle,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: l10n.adminBackupsRefresh,
                  icon: _loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  onPressed: _loading ? null : _load,
                ),
              ],
            ),
            SizedBox(height: AppTheme.spacingS),
            _buildBody(context, l10n),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    final result = _result;
    if (result == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final failure = result.failure;
    if (failure != null) {
      return _buildError(context, l10n, failure);
    }
    final status = result.status!;
    if (status.isEmpty && status.lastAttempt == null) {
      return Text(l10n.adminBackupNone, key: const Key('backup-empty'));
    }
    return _buildStatus(context, l10n, status);
  }

  Widget _buildError(
    BuildContext context,
    AppLocalizations l10n,
    BackupStatusFailure failure,
  ) {
    final message = switch (failure) {
      BackupStatusFailure.unauthorized => l10n.adminBackupErrorUnauthorized,
      BackupStatusFailure.forbidden => l10n.adminBackupErrorForbidden,
      BackupStatusFailure.cloudOff => l10n.adminBackupErrorCloudOff,
      BackupStatusFailure.network => l10n.adminBackupErrorNetwork,
    };
    return Row(
      key: const Key('backup-error'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
        SizedBox(width: AppTheme.spacingS),
        Expanded(child: Text(message)),
      ],
    );
  }

  Widget _buildStatus(
    BuildContext context,
    AppLocalizations l10n,
    BackupStatus status,
  ) {
    final colors = AppTheme.colorsOf(context);
    final ready = status.restoreReady;
    final last = status.lastSuccessfulBackup;
    final verification = status.lastVerification;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _row(
          context,
          l10n.adminBackupRestoreReady,
          ready ? l10n.adminBackupYes : l10n.adminBackupNo,
          valueColor: ready ? colors.success : colors.danger,
          valueKey: const Key('backup-restore-ready'),
        ),
        if (!ready)
          for (final reason in status.notReadyReasons)
            Padding(
              padding: EdgeInsets.only(bottom: AppTheme.spacingXS),
              child: Text(
                _notReadyText(l10n, reason),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        _row(
          context,
          l10n.adminBackupLastBackup,
          last == null ? l10n.adminBackupNone : _age(l10n, last),
          valueKey: const Key('backup-last-backup'),
        ),
        _row(
          context,
          l10n.adminBackupLastVerification,
          _verificationText(l10n, verification),
          valueColor: verification.result == 'failed' ? colors.danger : null,
          valueKey: const Key('backup-verification'),
        ),
        TextButton(
          onPressed: () => setState(() => _expanded = !_expanded),
          child: Text(
            _expanded
                ? l10n.adminBackupHideDetails
                : l10n.adminBackupShowDetails,
          ),
        ),
        if (_expanded) _buildDetails(context, l10n, status),
      ],
    );
  }

  Widget _buildDetails(
    BuildContext context,
    AppLocalizations l10n,
    BackupStatus status,
  ) {
    final attempt = status.lastAttempt;
    final days = status.retentionDays;
    final max = status.maxBackups;
    return Column(
      key: const Key('backup-details'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (days != null && max != null)
          _row(context, l10n.adminBackupRetention,
              l10n.adminBackupRetentionValue(days, max)),
        if (status.appVersion != null)
          _row(context, l10n.adminBackupAppVersion, status.appVersion!),
        if (status.environment != null)
          _row(context, l10n.adminBackupEnvironment, status.environment!),
        if (status.databaseReachable != null)
          _row(
            context,
            l10n.adminBackupDatabaseReachable,
            status.databaseReachable!
                ? l10n.adminBackupYes
                : l10n.adminBackupNo,
          ),
        _row(
          context,
          l10n.adminBackupLastAttempt,
          attempt == null
              ? l10n.adminBackupAttemptNotRecorded
              : _attemptText(l10n, attempt),
        ),
        Padding(
          padding: EdgeInsets.only(top: AppTheme.spacingS),
          child: Text(
            l10n.adminBackupNoRestoreTest,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
    Key? valueKey,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: AppTheme.spacingXS),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: Text(label)),
          Expanded(
            flex: 3,
            child: Text(
              value,
              key: valueKey,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _ageFromSeconds(AppLocalizations l10n, int seconds) {
    if (seconds < 60) return l10n.adminBackupAgeNow;
    if (seconds < 3600) return l10n.adminBackupAgeMinutes(seconds ~/ 60);
    if (seconds < 86400) return l10n.adminBackupAgeHours(seconds ~/ 3600);
    return l10n.adminBackupAgeDays(seconds ~/ 86400);
  }

  String _age(AppLocalizations l10n, BackupLastSuccess last) {
    final seconds = last.ageSeconds ??
        (last.completedAt == null
            ? null
            : DateTime.now().difference(last.completedAt!).inSeconds);
    return seconds == null
        ? l10n.adminBackupAttemptNotRecorded
        : _ageFromSeconds(l10n, seconds < 0 ? 0 : seconds);
  }

  String _verificationText(AppLocalizations l10n, BackupVerification v) {
    switch (v.result) {
      case 'passed':
        return l10n.adminBackupVerifyPassed;
      case 'failed':
        return l10n.adminBackupVerifyFailed(_reasonText(l10n, v.reason));
      default:
        return l10n.adminBackupVerifyNotRun;
    }
  }

  String _attemptText(AppLocalizations l10n, BackupAttempt attempt) {
    final at = attempt.at;
    final when = at == null
        ? ''
        : _ageFromSeconds(l10n, DateTime.now().difference(at).inSeconds);
    return attempt.ok
        ? l10n.adminBackupAttemptOk(when).trim()
        : l10n
            .adminBackupAttemptFailed(when, _reasonText(l10n, attempt.reason))
            .trim();
  }

  String _reasonText(AppLocalizations l10n, String? code) {
    switch (code) {
      case 'checksum_mismatch':
        return l10n.adminBackupReasonChecksumMismatch;
      case 'file_missing':
        return l10n.adminBackupReasonFileMissing;
      case 'empty_file':
        return l10n.adminBackupReasonEmptyFile;
      case 'error':
        return l10n.adminBackupReasonError;
      default:
        return l10n.adminBackupReasonUnknown;
    }
  }

  String _notReadyText(AppLocalizations l10n, String code) {
    switch (code) {
      case 'no_backup':
        return l10n.adminBackupNotReadyNoBackup;
      case 'not_verified':
        return l10n.adminBackupNotReadyNotVerified;
      case 'verification_failed':
        return l10n.adminBackupNotReadyVerificationFailed;
      case 'file_missing':
        return l10n.adminBackupNotReadyFileMissing;
      default:
        return l10n.adminBackupReasonUnknown;
    }
  }
}

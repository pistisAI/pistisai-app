/// Read-only backup status from `GET /backup-recovery/backup/status` (#1122).
///
/// Parsing is tolerant: unknown fields are ignored and optional ones (such as
/// `lastAttempt`) may be absent.
class BackupStatus {
  final bool restoreReady;

  /// Fixed reason codes from `restoreReadiness.reasons`.
  final List<String> notReadyReasons;
  final BackupLastSuccess? lastSuccessfulBackup;
  final BackupVerification lastVerification;
  final int? retentionDays;
  final int? maxBackups;
  final String? appVersion;
  final String? environment;
  final bool? databaseReachable;
  final BackupAttempt? lastAttempt;

  const BackupStatus({
    required this.restoreReady,
    this.notReadyReasons = const [],
    this.lastSuccessfulBackup,
    this.lastVerification = const BackupVerification(result: 'not_run'),
    this.retentionDays,
    this.maxBackups,
    this.appVersion,
    this.environment,
    this.databaseReachable,
    this.lastAttempt,
  });

  /// True when the server has no successful backup on record.
  bool get isEmpty => lastSuccessfulBackup == null;

  /// Parses the `status` object of the response body.
  factory BackupStatus.fromJson(Map<String, dynamic> json) {
    final readiness = _map(json['restoreReadiness']);
    final retention = _map(json['retention']);
    final instance = _map(json['instance']);
    final last = _map(json['lastSuccessfulBackup']);
    final verification = _map(json['lastVerification']);
    final attempt = _map(json['lastAttempt']);
    final reasons = readiness?['reasons'];
    return BackupStatus(
      restoreReady: readiness?['ready'] == true,
      notReadyReasons:
          reasons is List ? reasons.whereType<String>().toList() : const [],
      lastSuccessfulBackup:
          last == null ? null : BackupLastSuccess.fromJson(last),
      lastVerification: verification == null
          ? const BackupVerification(result: 'not_run')
          : BackupVerification.fromJson(verification),
      retentionDays: _int(retention?['retentionDays']),
      maxBackups: _int(retention?['maxBackups']),
      appVersion: instance?['appVersion'] as String?,
      environment: instance?['environment'] as String?,
      databaseReachable: instance?['databaseReachable'] as bool?,
      lastAttempt: attempt == null ? null : BackupAttempt.fromJson(attempt),
    );
  }
}

class BackupLastSuccess {
  final DateTime? completedAt;
  final int? ageSeconds;

  const BackupLastSuccess({this.completedAt, this.ageSeconds});

  factory BackupLastSuccess.fromJson(Map<String, dynamic> json) =>
      BackupLastSuccess(
        completedAt: _date(json['completedAt']),
        ageSeconds: _int(json['ageSeconds']),
      );
}

class BackupVerification {
  /// `passed`, `failed` or `not_run`.
  final String result;
  final DateTime? at;

  /// Fixed code on failure: checksum_mismatch, file_missing, empty_file, error.
  final String? reason;

  const BackupVerification({required this.result, this.at, this.reason});

  factory BackupVerification.fromJson(Map<String, dynamic> json) =>
      BackupVerification(
        result: (json['result'] as String?) ?? 'not_run',
        at: _date(json['at']),
        reason: json['reason'] as String?,
      );
}

/// Optional record of the most recent backup run (success or failure).
class BackupAttempt {
  final DateTime? at;
  final bool ok;
  final String? reason;

  const BackupAttempt({this.at, required this.ok, this.reason});

  factory BackupAttempt.fromJson(Map<String, dynamic> json) => BackupAttempt(
        at: _date(json['at']),
        ok: json['ok'] == true,
        reason: json['reason'] as String?,
      );
}

Map<String, dynamic>? _map(Object? value) =>
    value is Map<String, dynamic> ? value : null;

int? _int(Object? value) => value is num ? value.toInt() : null;

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

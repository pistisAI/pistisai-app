import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/backup_status.dart';
import 'auth_service.dart';
import 'cloud_egress.dart';

/// Why the backup status could not be shown.
enum BackupStatusFailure { unauthorized, forbidden, cloudOff, network }

/// Outcome of one status read: either [status] or a [failure].
class BackupStatusResult {
  final BackupStatus? status;
  final BackupStatusFailure? failure;

  const BackupStatusResult.ok(BackupStatus this.status) : failure = null;
  const BackupStatusResult.failed(BackupStatusFailure this.failure)
      : status = null;
}

/// Reads the read-only backup status (#1122). It never starts a backup,
/// verification or restore.
///
/// A request to a host that is not on this machine or the local network needs
/// the Cloud services switch; a local api-backend does not.
class BackupStatusService {
  static const String statusPath = '/backup-recovery/backup/status';

  final AuthService _authService;
  final Dio _dio;
  final Future<bool> Function()? _cloudAllowed;

  BackupStatusService({
    required AuthService authService,
    Dio? dio,
    Future<bool> Function()? cloudAllowed,
  })  : _authService = authService,
        _dio = dio ?? Dio(),
        _cloudAllowed = cloudAllowed {
    if (dio == null) {
      _dio.options.baseUrl = AppConfig.adminApiBaseUrl;
    }
    _dio.options.connectTimeout = const Duration(seconds: 15);
    _dio.options.receiveTimeout = const Duration(seconds: 15);
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        if (!CloudEgress.isLocalUri(options.uri) &&
            !await CloudEgress.consentAllows(_cloudAllowed)) {
          handler.reject(CloudEgress.blocked(options));
          return;
        }
        final token = await _authService.getAccessToken();
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
    ));
  }

  Future<BackupStatusResult> fetch() async {
    try {
      final response = await _dio.get<Object?>(statusPath);
      final body = response.data;
      final status = body is Map<String, dynamic> ? body['status'] : null;
      if (status is! Map<String, dynamic>) {
        return const BackupStatusResult.failed(BackupStatusFailure.network);
      }
      return BackupStatusResult.ok(BackupStatus.fromJson(status));
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel && e.error is StateError) {
        return const BackupStatusResult.failed(BackupStatusFailure.cloudOff);
      }
      switch (e.response?.statusCode) {
        case 401:
          return const BackupStatusResult.failed(
              BackupStatusFailure.unauthorized);
        case 403:
          return const BackupStatusResult.failed(BackupStatusFailure.forbidden);
      }
      return const BackupStatusResult.failed(BackupStatusFailure.network);
    } catch (_) {
      return const BackupStatusResult.failed(BackupStatusFailure.network);
    }
  }
}

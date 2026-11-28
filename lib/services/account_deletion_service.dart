import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'auth_service.dart';
import 'cloud_egress.dart';

/// Why a self-service account deletion did not happen.
enum AccountDeletionFailure {
  /// The Cloud services switch is off; the request was never sent.
  cloudOff,

  /// 401/403: the sign-in is no longer valid.
  unauthorized,

  /// 429: the server's limit of a few attempts per hour was reached.
  rateLimited,

  /// 409 `subscription_active`: a paid plan is still active, so the server
  /// deleted nothing. The person cancels the plan first.
  subscriptionActive,

  /// No response from the server (offline, DNS, timeout).
  network,

  /// Any other answer that is not a success.
  server,
}

/// Thrown by [AccountDeletionService.deleteAccount] unless the server
/// confirmed the deletion.
class AccountDeletionException implements Exception {
  const AccountDeletionException(this.failure, {this.detail = ''});

  final AccountDeletionFailure failure;

  /// Short technical detail (status code or server message), for display.
  final String detail;

  @override
  String toString() => 'AccountDeletionException($failure, $detail)';
}

/// Calls the server's self-service `POST /account/delete`.
///
/// The server hard-deletes the signed-in account and its data. A person
/// approves it by sending the exact confirmation phrase, so the app only sends
/// the call after the user typed it. The request goes through the Cloud
/// services gate ([CloudEgress]): with the switch off nothing is sent.
class AccountDeletionService {
  AccountDeletionService({
    required AuthService authService,
    Dio? dio,
    Future<bool> Function()? cloudAllowed,
  })  : _authService = authService,
        _dio = dio ?? Dio(),
        _cloudAllowed = cloudAllowed {
    _dio.options.baseUrl = AppConfig.apiBaseUrl;
    _dio.options.connectTimeout = AppConfig.gatewayTimeout;
    _dio.options.receiveTimeout = AppConfig.gatewayTimeout;
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (!await CloudEgress.consentAllows(_cloudAllowed)) {
            handler.reject(CloudEgress.blocked(options));
            return;
          }
          final token = await _authService.getValidatedAccessToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
      ),
    );
  }

  /// The phrase the API requires in the request body.
  static const String confirmationPhrase = 'DELETE MY ACCOUNT';

  final AuthService _authService;
  final Dio _dio;
  final Future<bool> Function()? _cloudAllowed;

  /// Deletes the account on the server. Completes normally only when the
  /// server answered success; otherwise throws [AccountDeletionException].
  Future<void> deleteAccount() async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        '/account/delete',
        data: <String, String>{'confirm': confirmationPhrase},
      );
    } on DioException catch (e) {
      throw _classify(e);
    }
    final data = response.data;
    final ok = response.statusCode == 200 &&
        data is Map &&
        data['success'] == true &&
        data['deleted'] == true;
    if (!ok) {
      throw AccountDeletionException(
        AccountDeletionFailure.server,
        detail: 'HTTP ${response.statusCode}',
      );
    }
  }

  AccountDeletionException _classify(DioException e) {
    if (e.type == DioExceptionType.cancel && e.error is StateError) {
      return const AccountDeletionException(AccountDeletionFailure.cloudOff);
    }
    final status = e.response?.statusCode;
    if (status == 429) {
      return const AccountDeletionException(
        AccountDeletionFailure.rateLimited,
        detail: 'HTTP 429',
      );
    }
    if (status == 401 || status == 403) {
      return AccountDeletionException(
        AccountDeletionFailure.unauthorized,
        detail: 'HTTP $status',
      );
    }
    final errorBody = e.response?.data;
    if (status == 409 &&
        errorBody is Map &&
        errorBody['code'] == 'subscription_active') {
      return const AccountDeletionException(
        AccountDeletionFailure.subscriptionActive,
        detail: 'HTTP 409',
      );
    }
    if (status == null) {
      return AccountDeletionException(
        AccountDeletionFailure.network,
        detail: e.type.name,
      );
    }
    final body = e.response?.data;
    final message =
        body is Map && body['error'] is String ? ' ${body['error']}' : '';
    return AccountDeletionException(
      AccountDeletionFailure.server,
      detail: 'HTTP $status$message',
    );
  }
}

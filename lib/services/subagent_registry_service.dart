import 'package:pistisai/config/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:pistisai/services/egress_guard.dart';

/// Subagent Registry Service
///
/// Manages subagent lifecycle through the database.
/// All agents (main, subagents, etc.) can access this registry.
/// The registry API answered with an error or could not be reached.
class SubagentRegistryException implements Exception {
  SubagentRegistryException(this.message, {this.statusCode});
  final String message;

  /// HTTP status, or null when the request itself failed.
  final int? statusCode;

  @override
  String toString() => message;
}

/// Thrown when no admin service answered the endpoint probe (#1580). The
/// app is expected to recover by clearing the error and rendering the
/// "Admin Center unavailable" state; retrying only after the user changes
/// the Hermes URL or restarts the admin service.
class SubagentRegistryUnavailableException extends SubagentRegistryException {
  SubagentRegistryUnavailableException(super.message, {required this.reason});

  /// Reason recorded by the admin endpoint resolver on its last probe.
  final String reason;

  @override
  String toString() => '$message (reason: $reason)';
}

class SubagentRegistryService {
  final String _apiBaseUrl;
  final http.Client _client;
  final Future<String?> Function()? _accessToken;
  Timer? _refreshTimer;

  /// [_accessToken] supplies the signed-in user's bearer token. The registry
  /// routes require it; without one every call is rejected with 401.
  ///
  /// When no admin endpoint has been resolved ([AppConfig.isAdminEndpointAvailable]
  /// is false and [apiBaseUrl] is null) the service starts in an
  /// "unavailable" state: every call throws
  /// [SubagentRegistryUnavailableException] without touching the network
  /// (#1580). Pass an explicit [apiBaseUrl] to skip the cached probe.
  SubagentRegistryService({
    String? apiBaseUrl,
    http.Client? client,
    this._accessToken,
  })  : _apiBaseUrl = apiBaseUrl ?? AppConfig.adminServerUrl,
        _client = client ?? EgressGuard.live.wrapClient();

  /// True when the cached admin endpoint probe reported no service.
  /// Calls fail fast in this state — no connection-refused log line.
  bool get isUnavailable =>
      _apiBaseUrl == AppConfig.adminServerUrlFallbackDesktop &&
      !AppConfig.isAdminEndpointAvailable;

  Future<Map<String, String>> _headers() async {
    final headers = {'Content-Type': 'application/json'};
    String? token;
    try {
      token = await _accessToken?.call();
    } catch (e) {
      debugPrint('SubagentRegistry: could not read access token: $e');
    }
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// Raise a typed "unavailable" exception without making a network call
  /// when the cached probe (#1580) reports no admin service. The exception
  /// carries the resolver's reason so the UI can render a clean
  /// "Admin Center unavailable" state instead of a noisy
  /// `Error listing subagents: Connection refused` line on every start.
  Never _throwIfUnavailable() {
    throw SubagentRegistryUnavailableException(
      'Admin service is not reachable; the subagent registry is offline',
      reason: AppConfig.adminEndpointReason ??
          'no admin service answered the endpoint probe',
    );
  }

  /// List all subagents (optionally filtered by status or agentId).
  ///
  /// Throws [SubagentRegistryException] when the API rejects the request or
  /// cannot be reached, so the screen can show why the list is empty.
  Future<List<Subagent>> listSubagents(
      {String? status, String? agentId}) async {
    if (isUnavailable) _throwIfUnavailable();

    final queryParams = <String, String>{};
    if (status != null) queryParams['status'] = status;
    if (agentId != null) queryParams['agentId'] = agentId;

    final uri = Uri.parse('$_apiBaseUrl/api/admin/subagents')
        .replace(queryParameters: queryParams);

    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: await _headers())
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('Error listing subagents: $e');
      throw SubagentRegistryException('Could not reach the agent registry: $e');
    }

    if (response.statusCode != 200) {
      debugPrint('Failed to list subagents: ${response.statusCode}');
      throw SubagentRegistryException(
        'Agent registry returned HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }

    final data = json.decode(response.body);
    if (data is Map && data['success'] == true) {
      return (data['subagents'] as List)
          .map((s) => Subagent.fromJson(s as Map<String, dynamic>))
          .toList();
    }
    throw SubagentRegistryException('Agent registry returned an invalid reply');
  }

  /// Register a new subagent
  Future<Subagent?> registerSubagent({
    required String subagentId,
    required String agentId,
    String? label,
    String? task,
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$_apiBaseUrl/api/admin/subagents'),
            headers: await _headers(),
            body: json.encode({
              'subagentId': subagentId,
              'agentId': agentId,
              'label': label,
              'task': task,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return Subagent.fromJson(data['subagent']);
        }
      }

      debugPrint('Failed to register subagent: ${response.statusCode}');
      return null;
    } catch (e) {
      debugPrint('Error registering subagent: $e');
      return null;
    }
  }

  /// Get a specific subagent by ID
  Future<Subagent?> getSubagent(String subagentId) async {
    try {
      final response = await _client.get(
        Uri.parse('$_apiBaseUrl/api/admin/subagents/$subagentId'),
        headers: await _headers(),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true) {
          return Subagent.fromJson(data['subagent']);
        }
      }

      debugPrint('Failed to get subagent: ${response.statusCode}');
      return null;
    } catch (e) {
      debugPrint('Error getting subagent: $e');
      return null;
    }
  }

  /// Update display label and/or task without touching execution state.
  Future<bool> updateMetadata(
    String subagentId, {
    String? label,
    String? task,
  }) async {
    try {
      final response = await _client
          .patch(
            Uri.parse('$_apiBaseUrl/api/admin/subagents/$subagentId/metadata'),
            headers: await _headers(),
            body: json.encode({
              'label': ?label,
              'task': ?task,
            }),
          )
          .timeout(const Duration(seconds: 10));
      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Error updating subagent metadata: $e');
      return false;
    }
  }

  /// Update subagent status
  Future<bool> updateStatus(
    String subagentId, {
    required SubagentStatus status,
    dynamic result,
    String? logs,
    String? error,
  }) async {
    try {
      final response = await _client
          .patch(
            Uri.parse('$_apiBaseUrl/api/admin/subagents/$subagentId/status'),
            headers: await _headers(),
            body: json.encode({
              'status': status.name,
              'result': ?result,
              'logs': ?logs,
              'error': ?error,
            }),
          )
          .timeout(const Duration(seconds: 10));

      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Error updating subagent status: $e');
      return false;
    }
  }

  /// Mark subagent as running
  Future<bool> markRunning(String subagentId) async {
    return updateStatus(subagentId, status: SubagentStatus.running);
  }

  /// Mark subagent as completed
  Future<bool> markCompleted(String subagentId,
      {dynamic result, String? logs}) async {
    return updateStatus(
      subagentId,
      status: SubagentStatus.completed,
      result: result,
      logs: logs,
    );
  }

  /// Mark subagent as failed
  Future<bool> markFailed(String subagentId,
      {String? error, String? logs}) async {
    return updateStatus(
      subagentId,
      status: SubagentStatus.failed,
      error: error,
      logs: logs,
    );
  }

  /// Remove a subagent from registry
  Future<bool> deleteSubagent(String subagentId) async {
    try {
      final response = await _client.delete(
        Uri.parse('$_apiBaseUrl/api/admin/subagents/$subagentId'),
        headers: await _headers(),
      ).timeout(const Duration(seconds: 10));

      return response.statusCode == 200;
    } catch (e) {
      debugPrint('Error deleting subagent: $e');
      return false;
    }
  }

  /// Start auto-refresh for monitoring
  void startAutoRefresh({Duration interval = const Duration(seconds: 30)}) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(interval, (_) {
      // Auto-refresh logic can be implemented here
    });
  }

  /// Stop auto-refresh
  void stopAutoRefresh() {
    _refreshTimer?.cancel();
  }

  /// Dispose resources
  void dispose() {
    stopAutoRefresh();
    _client.close();
  }
}

/// Model representing a subagent
class Subagent {
  final int? id;
  final String subagentId;
  final String? label;
  final String agentId;
  final String? task;
  final SubagentStatus status;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final dynamic result;
  final String? logs;
  final String? errorMessage;

  Subagent({
    this.id,
    required this.subagentId,
    this.label,
    required this.agentId,
    this.task,
    required this.status,
    required this.createdAt,
    this.startedAt,
    this.completedAt,
    this.result,
    this.logs,
    this.errorMessage,
  });

  factory Subagent.fromJson(Map<String, dynamic> json) {
    return Subagent(
      id: json['id'] as int?,
      subagentId: json['subagent_id'] as String,
      label: json['label'] as String?,
      agentId: json['agent_id'] as String,
      task: json['task'] as String?,
      status: _parseStatus(json['status'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
      startedAt: json['started_at'] != null
          ? DateTime.parse(json['started_at'] as String)
          : null,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String)
          : null,
      result: json['result_json'],
      logs: json['logs'] as String?,
      errorMessage: json['error_message'] as String?,
    );
  }

  static SubagentStatus _parseStatus(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return SubagentStatus.pending;
      case 'running':
        return SubagentStatus.running;
      case 'completed':
        return SubagentStatus.completed;
      case 'failed':
        return SubagentStatus.failed;
      default:
        return SubagentStatus.pending;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'subagent_id': subagentId,
      'label': label,
      'agent_id': agentId,
      'task': task,
      'status': status.name,
      'created_at': createdAt.toIso8601String(),
      'started_at': startedAt?.toIso8601String(),
      'completed_at': completedAt?.toIso8601String(),
      'result_json': result,
      'logs': logs,
      'error_message': errorMessage,
    };
  }

  @override
  String toString() {
    return 'Subagent($subagentId, status: $status, task: $task)';
  }
}

/// Subagent status enum
enum SubagentStatus {
  pending,
  running,
  completed,
  failed,
}

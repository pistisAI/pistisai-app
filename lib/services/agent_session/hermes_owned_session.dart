import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import 'harness_event.dart';

/// Id from `POST /api/sessions` (`{"session": {"id": ...}}`).
String? ownedSessionIdFromBody(Object? decoded) {
  if (decoded is! Map) return null;
  final session = decoded['session'];
  if (session is Map) {
    final id = session['id'];
    if (id is String && id.trim().isNotEmpty) return id.trim();
  }
  final direct = decoded['id'] ?? decoded['session_id'];
  if (direct is String && direct.trim().isNotEmpty) return direct.trim();
  return null;
}

/// Assistant text from `POST /api/sessions/{id}/chat`.
String? ownedSessionReplyFromBody(Object? decoded) {
  if (decoded is! Map) return null;
  final message = decoded['message'];
  if (message is Map && message['content'] is String) {
    return message['content'] as String;
  }
  final content = decoded['content'];
  if (content is String) return content;
  return null;
}

/// One Server-Sent Event from `/api/sessions/{id}/chat/stream`.
class HermesSseEvent {
  const HermesSseEvent({required this.name, required this.data});

  final String name;
  final Map<String, Object?> data;
}

/// Incremental parser. Comment lines (`: keepalive`) are skipped.
class HermesSseParser {
  String _buffer = '';
  String? _name;
  final StringBuffer _data = StringBuffer();

  List<HermesSseEvent> add(String chunk) {
    _buffer += chunk;
    final events = <HermesSseEvent>[];
    while (true) {
      final breakAt = _buffer.indexOf('\n');
      if (breakAt < 0) break;
      var line = _buffer.substring(0, breakAt);
      _buffer = _buffer.substring(breakAt + 1);
      if (line.endsWith('\r')) {
        line = line.substring(0, line.length - 1);
      }
      if (line.isEmpty) {
        if (_name != null || _data.isNotEmpty) {
          events.add(HermesSseEvent(
            name: _name ?? 'message',
            data: _decodeData(_data.toString()),
          ));
        }
        _name = null;
        _data.clear();
        continue;
      }
      if (line.startsWith(':')) continue;
      if (line.startsWith('event:')) {
        _name = line.substring('event:'.length).trim();
      } else if (line.startsWith('data:')) {
        var value = line.substring('data:'.length);
        if (value.startsWith(' ')) value = value.substring(1);
        if (_data.isNotEmpty) _data.write('\n');
        _data.write(value);
      }
    }
    return events;
  }

  static Map<String, Object?> _decodeData(String raw) {
    if (raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, Object?>.from(decoded);
      }
    } catch (_) {}
    return <String, Object?>{'raw': raw};
  }
}

/// Translates one session-stream event into a harness event, or null when
/// the chat layer does not need it (keepalives, commentary, run.started).
HarnessEvent? harnessEventForSse({
  required String channelId,
  required HermesSseEvent event,
}) {
  final data = event.data;
  final messageId = data['message_id'] is String
      ? data['message_id'] as String
      : channelId;
  switch (event.name) {
    case 'assistant.delta':
      final text = data['delta'];
      if (text is! String || text.isEmpty) return null;
      return HarnessDelta(
        channelId: channelId,
        messageId: messageId,
        text: text,
      );
    case 'assistant.completed':
      final content = data['content'];
      return HarnessMessageCompleted(
        channelId: channelId,
        message: HarnessMessage(
          id: messageId,
          role: HarnessRole.assistant,
          content: content is String ? content : '',
          createdAt: DateTime.now().toUtc(),
        ),
      );
    case 'tool.started':
    case 'tool.completed':
    case 'tool.failed':
      final toolName = data['tool_name'] is String
          ? data['tool_name'] as String
          : 'tool';
      final toolCallId = data['tool_call_id'] is String
          ? data['tool_call_id'] as String
          : '$messageId:$toolName:${data['seq'] ?? event.name}';
      if (event.name == 'tool.started') {
        return HarnessToolStarted(
          channelId: channelId,
          toolCallId: toolCallId,
          toolName: toolName,
        );
      }
      return HarnessToolFinished(
        channelId: channelId,
        toolCallId: toolCallId,
        toolName: toolName,
        failed: event.name == 'tool.failed',
      );
    case 'approval.request':
      final runId = data['run_id'];
      final requestId = data['request_id'];
      // Without both ids the request cannot be answered. Dropping it would
      // leave the run waiting on a person who was never asked, so say so.
      if (runId is! String ||
          runId.isEmpty ||
          requestId is! String ||
          requestId.isEmpty) {
        return HarnessError(
          channelId: channelId,
          code: HarnessErrorCode.approvalUnreadable,
          message: 'The agent asked for approval in a form this app cannot '
              'answer, so that action did not run.',
        );
      }
      final command = data['command'];
      final description = data['description'];
      final choices = data['choices'];
      return HarnessApprovalRequested(
        channelId: channelId,
        runId: runId,
        requestId: requestId,
        command: command is String ? command : '',
        description: description is String ? description : '',
        choices: choices is List
            ? <String>[for (final c in choices) if (c is String) c]
            : const <String>[],
      );
    case 'run.failed':
    case 'error':
      final message = data['message'] ?? data['error'];
      return HarnessError(
        channelId: channelId,
        message: message is String && message.isNotEmpty
            ? message
            : 'The agent could not complete that request.',
        retryable: event.name == 'error',
      );
    case 'run.cancelled':
      return HarnessCancelled(channelId: channelId);
    default:
      return null;
  }
}

/// The `message` and `code` of a `{"error": {...}}` JSON error body, when it
/// decodes. Returns null when the body is not JSON or has no error object.
({String? code, String? message})? hermesErrorFromBody(String body) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } catch (_) {
    return null;
  }
  if (decoded is! Map) return null;
  final error = decoded['error'];
  if (error is Map) {
    final code = error['code'];
    final message = error['message'];
    return (
      code: code is String ? code : null,
      message: message is String && message.isNotEmpty ? message : null,
    );
  }
  final message = decoded['message'];
  return (
    code: null,
    message: message is String && message.isNotEmpty ? message : null,
  );
}

/// The session id named by an `invalid_title` error message
/// (`Title 'x' is already in use by session <id>`), or null when the runtime
/// phrased it differently and the id must be resolved by listing sessions.
String? sessionIdFromInvalidTitle(String message) {
  final match =
      RegExp(r'by\s+session:?\s+([A-Za-z0-9_-]+)').firstMatch(message);
  if (match == null) return null;
  final id = match.group(1)!.replaceFirst(RegExp(r'[.,;:]+$'), '');
  return id.isEmpty ? null : id;
}

/// Outcome of `POST /api/sessions` in [HermesOwnedSessionApi.create].
sealed class HermesSessionCreateResult {
  const HermesSessionCreateResult();
}

/// 200/201: a session was created with the returned [sessionId].
final class HermesSessionCreated extends HermesSessionCreateResult {
  const HermesSessionCreated(this.sessionId);

  final String sessionId;
}

/// 400 `invalid_title`: the requested title already belongs to an existing
/// session. [sessionId] is that session's id when it could be read from the
/// runtime's error message (so the caller can adopt it instead of creating a
/// duplicate), or null when the message did not name one.
final class HermesSessionTitleTaken extends HermesSessionCreateResult {
  const HermesSessionTitleTaken({required this.message, this.sessionId});

  final String message;
  final String? sessionId;
}

/// Any other non-2xx response. [message] is the runtime's own explanation when
/// one should be surfaced (a 4xx body), and null for server errors and empty
/// bodies.
final class HermesSessionCreateFailed extends HermesSessionCreateResult {
  const HermesSessionCreateFailed({required this.statusCode, this.message});

  final int statusCode;
  final String? message;
}

/// HTTP calls for an API-server-owned Hermes session (#1066, #1068).
class HermesOwnedSessionApi {
  HermesOwnedSessionApi({
    required this.baseUrl,
    required this.headers,
    required this.client,
  });

  final String baseUrl;
  final Map<String, String> Function() headers;
  final http.Client client;

  /// Creates an API-server-owned session (`POST /api/sessions`).
  ///
  /// [title] is optional: when null or empty, no title is sent and Hermes
  /// generates one. Sending a single hard-coded title for every turn's
  /// session collides on the second create (#1415), so callers pass a
  /// per-conversation title or none at all.
  Future<HermesSessionCreateResult> create({
    String? title,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final response = await client
        .post(
          Uri.parse('$baseUrl/api/sessions'),
          headers: headers(),
          body: jsonEncode(<String, Object?>{
            'source': 'api_server',
            if (title != null && title.isNotEmpty) 'title': title,
          }),
        )
        .timeout(timeout);
    if (response.statusCode == 200 || response.statusCode == 201) {
      final id = ownedSessionIdFromBody(jsonDecode(response.body));
      if (id != null && id.isNotEmpty) return HermesSessionCreated(id);
      debugPrint('[Hermes] session create 201 without a session id');
      return HermesSessionCreateFailed(
        statusCode: response.statusCode,
        message: 'Hermes created a session but did not return its id.',
      );
    }

    final error = hermesErrorFromBody(response.body);
    if (response.statusCode == 400 &&
        error != null &&
        error.code == 'invalid_title') {
      final message = error.message ?? response.body;
      return HermesSessionTitleTaken(
        message: message,
        sessionId: message.isEmpty ? null : sessionIdFromInvalidTitle(message),
      );
    }

    debugPrint('[Hermes] session create refused: HTTP ${response.statusCode}'
        '${error?.message != null ? ' - ${error!.message}' : ''}');
    // A 4xx explanation is worth surfacing; a server error is not (#1415).
    final surfaced = response.statusCode >= 400 && response.statusCode < 500
        ? (error?.message ??
            (response.body.trim().isEmpty ? null : response.body))
        : null;
    return HermesSessionCreateFailed(
      statusCode: response.statusCode,
      message: surfaced,
    );
  }

  Future<String?> chat({
    required String sessionId,
    required String message,
  }) async {
    final response = await client
        .post(
          Uri.parse(
            '$baseUrl/api/sessions/${Uri.encodeComponent(sessionId)}/chat',
          ),
          headers: headers(),
          body: jsonEncode(<String, Object?>{'message': message}),
        )
        .timeout(const Duration(minutes: 10));
    if (response.statusCode != 200) return null;
    return ownedSessionReplyFromBody(jsonDecode(response.body));
  }

  /// Answers a pending approval with `POST /v1/runs/{runId}/approval`.
  ///
  /// [approve] sends `once` (this one call only), otherwise `deny`; the app
  /// never sends `session` or `always`. True only when Hermes says it
  /// resolved the request; a 409 (nothing pending, for example after the
  /// runtime's own timeout) or `resolved: false` is false.
  Future<bool> respondApproval({
    required String runId,
    required String requestId,
    required bool approve,
  }) async {
    final response = await client
        .post(
          Uri.parse(
            '$baseUrl/v1/runs/${Uri.encodeComponent(runId)}/approval',
          ),
          headers: headers(),
          body: jsonEncode(<String, Object?>{
            'choice': approve ? 'once' : 'deny',
            'request_id': requestId,
          }),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return false;
    try {
      final decoded = jsonDecode(response.body);
      return decoded is Map && decoded['resolved'] != false;
    } catch (_) {
      return false;
    }
  }

  /// True when the session is gone (deleted, or already absent).
  Future<bool> delete(String sessionId) async {
    final response = await client
        .delete(
          Uri.parse(
            '$baseUrl/api/sessions/${Uri.encodeComponent(sessionId)}',
          ),
          headers: headers(),
        )
        .timeout(const Duration(seconds: 15));
    return response.statusCode == 200 ||
        response.statusCode == 204 ||
        response.statusCode == 404;
  }

  /// `POST /v1/runs/{run_id}/stop`. True when Hermes accepted the stop, or
  /// the run had already ended.
  Future<bool> stopRun(String runId) async {
    final response = await client
        .post(
          Uri.parse('$baseUrl/v1/runs/${Uri.encodeComponent(runId)}/stop'),
          headers: headers(),
        )
        .timeout(const Duration(seconds: 5));
    return response.statusCode == 200 ||
        response.statusCode == 202 ||
        response.statusCode == 409;
  }

  /// Opens `POST /api/sessions/{id}/chat/stream` and yields harness events.
  ///
  /// [onRunId] receives the run id Hermes puts in every event of the turn
  /// (the first one is `run.started`), so the turn can be stopped.
  ///
  /// Cancelling the returned subscription closes the HTTP response at once
  /// (an `async*` generator would only notice at its next event), which also
  /// makes Hermes interrupt the run.
  Stream<HarnessEvent> chatStream({
    required String channelId,
    required String sessionId,
    required String message,
    void Function(String runId)? onRunId,
  }) {
    late final StreamController<HarnessEvent> out;
    StreamSubscription<List<int>>? body;
    var closed = false;

    void finish() {
      if (!out.isClosed) unawaited(out.close());
    }

    Future<void> run() async {
      try {
        final request = http.Request(
          'POST',
          Uri.parse(
            '$baseUrl/api/sessions/${Uri.encodeComponent(sessionId)}'
            '/chat/stream',
          ),
        );
        request.headers.addAll(headers());
        request.headers['Accept'] = 'text/event-stream';
        request.body = jsonEncode(<String, Object?>{'message': message});
        final response = await client.send(request);
        if (closed) {
          unawaited(response.stream.listen(null).cancel());
          return;
        }
        if (response.statusCode != 200) {
          out.add(HarnessError(
            channelId: channelId,
            message: 'Hermes did not start the turn (${response.statusCode}).',
            retryable: response.statusCode >= 500,
          ));
          finish();
          return;
        }
        final parser = HermesSseParser();
        var sawTerminal = false;
        body = response.stream.listen(
          (bytes) {
            for (final event in parser.add(utf8.decode(bytes))) {
              if (closed) return;
              final runId = event.data['run_id'];
              if (onRunId != null && runId is String && runId.isNotEmpty) {
                onRunId(runId);
              }
              final harness =
                  harnessEventForSse(channelId: channelId, event: event);
              if (harness == null) continue;
              if (harness is HarnessMessageCompleted ||
                  harness is HarnessError ||
                  harness is HarnessCancelled) {
                sawTerminal = true;
              }
              out.add(harness);
            }
          },
          onError: (Object error, StackTrace stack) {
            if (!closed) out.addError(error, stack);
            finish();
          },
          onDone: () {
            if (!sawTerminal && !closed) {
              out.add(HarnessError(
                channelId: channelId,
                message: 'The agent stream ended before a reply.',
                retryable: true,
              ));
            }
            finish();
          },
          cancelOnError: true,
        );
      } catch (error, stack) {
        if (!closed) out.addError(error, stack);
        finish();
      }
    }

    out = StreamController<HarnessEvent>(
      onListen: () => unawaited(run()),
      onCancel: () async {
        closed = true;
        await body?.cancel();
      },
    );
    return out.stream;
  }
}

/// Network client for the IMAP connector (#1124).
///
/// The only host it contacts is the mail server the person typed, directly
/// from this device, and only while a tool call or a "Test connection" runs.
/// It has no send path: there is no SMTP code in this app, and drafts are
/// kept inside the app. Credentials come from the vault per call and are not
/// logged, returned, or put in an audit row.
library;

import '../connector_models.dart';
import '../connector_runtime.dart';
import 'imap_connection_settings.dart';
import 'imap_connector_adapter.dart';
import 'imap_mail_session.dart';

/// A draft written inside the app. It is not in the mailbox and was not sent.
class MailDraft {
  final String id;
  final String to;
  final String subject;
  final String body;
  final DateTime createdAt;

  const MailDraft({
    required this.id,
    required this.to,
    required this.subject,
    required this.body,
    required this.createdAt,
  });
}

/// Where in-app drafts live. The default keeps them in memory only; a draft
/// is lost when the app closes until a persistent store replaces this.
abstract class MailDraftStore {
  Future<MailDraft> add(
    String accountId, {
    required String to,
    required String subject,
    required String body,
  });

  Future<List<MailDraft>> list(String accountId);

  /// Drop every draft of an account, for example on revoke.
  Future<void> clear(String accountId);
}

class InMemoryMailDraftStore implements MailDraftStore {
  final Map<String, List<MailDraft>> _drafts = {};
  int _counter = 0;

  @override
  Future<MailDraft> add(
    String accountId, {
    required String to,
    required String subject,
    required String body,
  }) async {
    final draft = MailDraft(
      id: 'draft-${++_counter}',
      to: to,
      subject: subject,
      body: body,
      createdAt: DateTime.now(),
    );
    _drafts.putIfAbsent(accountId, () => []).add(draft);
    return draft;
  }

  @override
  Future<List<MailDraft>> list(String accountId) async =>
      List.unmodifiable(_drafts[accountId] ?? const <MailDraft>[]);

  @override
  Future<void> clear(String accountId) async => _drafts.remove(accountId);
}

/// What "Test connection" learned. Never carries the credential.
class ImapTestResult {
  final bool ok;
  final ImapFailure? failure;

  const ImapTestResult.success() : ok = true, failure = null;
  const ImapTestResult.failure(this.failure) : ok = false;
}

class ImapConnectorClient implements ConnectorClient {
  ImapConnectorClient({required this.sessionFactory, MailDraftStore? drafts})
    : drafts = drafts ?? InMemoryMailDraftStore();

  final ImapMailSessionFactory sessionFactory;
  final MailDraftStore drafts;

  static const int defaultListLimit = 20;
  static const int maxListLimit = 100;
  static const int maxDraftBodyChars = 50000;

  @override
  Uri authorizationLink(String operationId, List<ConnectorScope> scopes) =>
      const ImapConnectorAdapter().localLink(operationId);

  /// IMAP has no grant held by the mail server to drop. Always false, so the
  /// caller never claims the server forgot the password: the credential is
  /// deleted from this device, and an app password is withdrawn at the
  /// mail provider.
  @override
  Future<bool> revokeRemote(String accountId, String credential) async {
    await drafts.clear(accountId);
    return false;
  }

  /// Open a connection, sign in, close. Used by "Test connection".
  Future<ImapTestResult> test(ImapConnectionSettings settings) async {
    if (!settings.isValid) {
      return const ImapTestResult.failure(ImapFailure.invalidSettings);
    }
    final session = sessionFactory();
    try {
      await session.open(settings);
      return const ImapTestResult.success();
    } on ImapSessionException catch (error) {
      return ImapTestResult.failure(error.failure);
    } catch (_) {
      return const ImapTestResult.failure(ImapFailure.protocol);
    } finally {
      await session.close();
    }
  }

  @override
  Future<ConnectorResult> execute(
    String accountId,
    String credential,
    ConnectorRequest request,
  ) async {
    switch (request.toolId) {
      case ImapConnectorAdapter.listTool:
        return _withSession(credential, (session) async {
          final limit = _limit(request.params['limit']);
          final ids = await session.listRecent(limit);
          return [
            for (final id in ids) {'id': id},
          ];
        });
      case ImapConnectorAdapter.readTool:
        final id = request.params['id'];
        if (id is! String || id.trim().isEmpty) {
          return const ConnectorResult.failure('INVALID_ARGUMENTS');
        }
        return _withSession(credential, (session) async {
          final message = await session.read(id.trim());
          return message.toJson();
        });
      case ImapConnectorAdapter.draftTool:
        return _draft(accountId, request.params);
      default:
        return const ConnectorResult.failure('TOOL_NOT_FOUND');
    }
  }

  Future<ConnectorResult> _draft(
    String accountId,
    Map<String, Object?> params,
  ) async {
    final to = params['to'];
    final subject = params['subject'];
    final body = params['body'];
    if (to is! String ||
        subject is! String ||
        body is! String ||
        to.trim().isEmpty ||
        body.length > maxDraftBodyChars) {
      return const ConnectorResult.failure('INVALID_ARGUMENTS');
    }
    final draft = await drafts.add(
      accountId,
      to: to.trim(),
      subject: subject,
      body: body,
    );
    // The draft stays in the app. Nothing was sent and nothing was written
    // to the mailbox.
    return ConnectorResult.success({'draftId': draft.id});
  }

  int _limit(Object? raw) {
    final value = raw is int ? raw : defaultListLimit;
    if (value < 1) return 1;
    return value > maxListLimit ? maxListLimit : value;
  }

  Future<ConnectorResult> _withSession(
    String credential,
    Future<Object?> Function(ImapMailSession session) action,
  ) async {
    final settings = ImapConnectionSettings.tryParse(credential);
    if (settings == null) {
      return const ConnectorResult.failure('CONNECTION_REQUIRED');
    }
    final session = sessionFactory();
    try {
      await session.open(settings);
      return ConnectorResult.success(await action(session));
    } on ImapSessionException catch (error) {
      return ConnectorResult.failure(_errorCode(error.failure));
    } catch (_) {
      return const ConnectorResult.failure('PROVIDER_ERROR');
    } finally {
      await session.close();
    }
  }

  static String _errorCode(ImapFailure failure) {
    switch (failure) {
      case ImapFailure.authFailed:
      case ImapFailure.invalidSettings:
        // The stored credential no longer works: the person must reconnect.
        return 'CONNECTION_REQUIRED';
      case ImapFailure.notFound:
        return 'INVALID_ARGUMENTS';
      case ImapFailure.unreachable:
      case ImapFailure.timeout:
      case ImapFailure.tlsFailed:
      case ImapFailure.tooLarge:
      case ImapFailure.protocol:
        return 'PROVIDER_ERROR';
    }
  }
}

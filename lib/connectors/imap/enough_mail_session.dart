/// Real IMAP session on the `enough_mail` package (#1124). Needs `dart:io`;
/// the web build gets the stub in `imap_session_factory_stub.dart` instead.
///
/// Guarantees, each covered by a test:
/// - TLS is required. Plaintext is refused unless the host is loopback, and
///   with STARTTLS the login is only sent after the upgrade succeeded.
/// - Certificates are checked by the platform; no bad-certificate callback.
/// - The inbox is opened with EXAMINE (read-only) and messages are fetched
///   with BODY.PEEK, so the mailbox is not changed and nothing is marked read.
/// - Every call has a timeout. There is no redirect concept in IMAP.
/// - Package logging stays off, so no protocol line (the LOGIN command
///   included) is printed anywhere.
library;

import 'dart:async';
import 'dart:io';

import 'package:enough_mail/enough_mail.dart';

import 'imap_connection_settings.dart';
import 'imap_mail_session.dart';

/// Messages above this size are not fetched.
const int imapMaxMessageBytes = 2 * 1024 * 1024;

/// Characters of body text handed to the caller.
const int imapMaxBodyChars = 20000;

class EnoughMailSession implements ImapMailSession {
  EnoughMailSession({
    this.connectTimeout = const Duration(seconds: 15),
    this.commandTimeout = const Duration(seconds: 30),
  });

  final Duration connectTimeout;
  final Duration commandTimeout;

  ImapClient? _client;
  int? _uidValidity;

  @override
  Future<void> open(ImapConnectionSettings settings) async {
    if (!settings.isValid) {
      throw const ImapSessionException(ImapFailure.invalidSettings);
    }
    final client = ImapClient(
      isLogEnabled: false,
      defaultResponseTimeout: commandTimeout,
      defaultWriteTimeout: commandTimeout,
    );
    _client = client;
    try {
      await client.connectToServer(
        settings.host.trim(),
        settings.port,
        isSecure: settings.security == ImapSecurity.tls,
        timeout: connectTimeout,
      );
    } catch (error) {
      await close();
      throw ImapSessionException(_connectFailure(error));
    }
    try {
      if (settings.security == ImapSecurity.startTls) {
        await client.startTls();
      }
    } catch (error) {
      await close();
      // The login has not been sent: it never goes over a plain channel.
      throw ImapSessionException(_connectFailure(error, tlsStage: true));
    }
    try {
      await client.login(settings.username.trim(), settings.password);
    } catch (error) {
      await close();
      throw ImapSessionException(
        error is TimeoutException || error is SocketException
            ? _connectFailure(error)
            : ImapFailure.authFailed,
      );
    }
    try {
      final box = await client.examineMailbox(
        Mailbox(
          encodedName: 'INBOX',
          encodedPath: 'INBOX',
          flags: [],
          pathSeparator: '/',
        ),
      );
      _uidValidity = box.uidValidity;
    } catch (error) {
      await close();
      throw ImapSessionException(_commandFailure(error));
    }
  }

  @override
  Future<List<String>> listRecent(int limit) async {
    final client = _requireClient();
    final validity = _uidValidity ?? 0;
    try {
      final found = await client.uidSearchMessages(searchCriteria: 'ALL');
      final uids = found.matchingSequence?.toList() ?? const <int>[];
      final sorted = [...uids]..sort();
      final newest = sorted.reversed.take(limit).toList(growable: false);
      return [for (final uid in newest) _id(validity, uid)];
    } catch (error) {
      throw ImapSessionException(_commandFailure(error));
    }
  }

  @override
  Future<ImapMessageContent> read(String id) async {
    final client = _requireClient();
    final uid = _uidFromId(id);
    if (uid == null) {
      throw const ImapSessionException(ImapFailure.notFound);
    }
    try {
      final sizeResult = await client.uidFetchMessage(uid, '(UID RFC822.SIZE)');
      if (sizeResult.messages.isEmpty) {
        throw const ImapSessionException(ImapFailure.notFound);
      }
      final size = sizeResult.messages.first.size;
      if (size != null && size > imapMaxMessageBytes) {
        throw const ImapSessionException(ImapFailure.tooLarge);
      }
      final result = await client.uidFetchMessage(uid, '(UID BODY.PEEK[])');
      if (result.messages.isEmpty) {
        throw const ImapSessionException(ImapFailure.notFound);
      }
      final message = result.messages.first;
      return ImapMessageContent(
        id: id,
        from: _from(message),
        subject: _clean(message.decodeSubject() ?? ''),
        body: _bodyText(message),
      );
    } on ImapSessionException {
      rethrow;
    } catch (error) {
      throw ImapSessionException(_commandFailure(error));
    }
  }

  @override
  Future<void> close() async {
    final client = _client;
    _client = null;
    _uidValidity = null;
    if (client == null) return;
    try {
      if (client.isLoggedIn) {
        await client.logout().timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Closing must not fail the caller.
    }
    try {
      await client.disconnect();
    } catch (_) {}
  }

  ImapClient _requireClient() {
    final client = _client;
    if (client == null) {
      throw const ImapSessionException(ImapFailure.protocol);
    }
    return client;
  }

  /// `<uidvalidity>-<uid>`: an id from before the server renumbered the
  /// mailbox no longer matches and reads as not found, never as another mail.
  String _id(int validity, int uid) => '$validity-$uid';

  int? _uidFromId(String id) {
    final parts = id.split('-');
    if (parts.length != 2) return null;
    final validity = int.tryParse(parts[0]);
    final uid = int.tryParse(parts[1]);
    if (validity == null || uid == null || uid < 1) return null;
    if (validity != (_uidValidity ?? 0)) return null;
    return uid;
  }

  String _from(MimeMessage message) {
    final from = message.from;
    if (from != null && from.isNotEmpty) {
      final first = from.first;
      final name = first.personalName?.trim() ?? '';
      final email = first.email;
      return _clean(name.isEmpty ? email : '$name <$email>');
    }
    return _clean(message.decodeHeaderValue('from') ?? '');
  }

  String _bodyText(MimeMessage message) {
    var text = message.decodeTextPlainPart();
    if (text == null || text.trim().isEmpty) {
      final html = message.decodeTextHtmlPart();
      text = html == null ? '' : _stripHtml(html);
    }
    final trimmed = text.trim();
    return trimmed.length <= imapMaxBodyChars
        ? trimmed
        : trimmed.substring(0, imapMaxBodyChars);
  }

  static String _stripHtml(String html) {
    return html
        .replaceAll(
          RegExp(
            r'<(script|style)[^>]*>.*?</\1>',
            caseSensitive: false,
            dotAll: true,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _clean(String value) =>
      value.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();

  static ImapFailure _connectFailure(Object error, {bool tlsStage = false}) {
    if (error is TimeoutException) return ImapFailure.timeout;
    // enough_mail reports a missing greeting as a client error, not a timeout.
    if (error is ImapException &&
        (error.message ?? '').startsWith('no server greeting')) {
      return ImapFailure.timeout;
    }
    if (error is HandshakeException || error is TlsException) {
      return ImapFailure.tlsFailed;
    }
    if (error is SocketException) return ImapFailure.unreachable;
    return tlsStage ? ImapFailure.tlsFailed : ImapFailure.protocol;
  }

  static ImapFailure _commandFailure(Object error) {
    if (error is TimeoutException) return ImapFailure.timeout;
    if (error is SocketException) return ImapFailure.unreachable;
    return ImapFailure.protocol;
  }
}

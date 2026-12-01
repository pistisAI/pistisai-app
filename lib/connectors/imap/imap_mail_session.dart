/// The mail-server side of the IMAP connector, behind an interface (#1124).
///
/// One session is one connection: connect, read, close. Nothing here can send
/// mail or change the mailbox; the interface has no such method, and the real
/// implementation opens the mailbox read-only (IMAP EXAMINE) and fetches with
/// BODY.PEEK so messages are not marked as read.
library;

import 'imap_connection_settings.dart';

/// Why a session call failed. Stable codes; the message never has secrets.
enum ImapFailure {
  /// Settings refused before any network use (for example plaintext to a
  /// non-loopback host).
  invalidSettings,

  /// The server could not be reached.
  unreachable,

  /// The server did not answer in time.
  timeout,

  /// The server's certificate or TLS could not be trusted.
  tlsFailed,

  /// The server refused the username or password.
  authFailed,

  /// The message id is unknown or no longer valid.
  notFound,

  /// The message is larger than the connector reads.
  tooLarge,

  /// Anything else the server or the protocol did.
  protocol,
}

class ImapSessionException implements Exception {
  final ImapFailure failure;
  const ImapSessionException(this.failure);

  @override
  String toString() => 'ImapSessionException(${failure.name})';
}

/// One message as the triage contract wants it.
class ImapMessageContent {
  final String id;
  final String from;
  final String subject;
  final String body;

  const ImapMessageContent({
    required this.id,
    required this.from,
    required this.subject,
    required this.body,
  });

  Map<String, Object?> toJson() => {
    'id': id,
    'from': from,
    'subject': subject,
    'body': body,
  };
}

abstract class ImapMailSession {
  /// Connect and sign in. TLS is required unless the host is loopback.
  Future<void> open(ImapConnectionSettings settings);

  /// Message ids of the newest messages in the inbox, newest first.
  Future<List<String>> listRecent(int limit);

  Future<ImapMessageContent> read(String id);

  /// Close the connection. Safe to call twice.
  Future<void> close();
}

/// Creates a session per call. The real factory needs `dart:io`.
typedef ImapMailSessionFactory = ImapMailSession Function();

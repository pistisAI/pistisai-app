/// Models for email triage (#1281).
///
/// A [MailboxMessage] only lives in memory while one message is classified.
/// A [TriageDecision] holds no subject, sender or body: it is the only thing
/// that is logged or sent anywhere.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

enum TriageCategory { urgent, routine, spam }

/// Which classifier produced the category.
enum TriageSource { model, rules }

/// One message as returned by a mailbox read tool.
class MailboxMessage {
  final String id;
  final String from;
  final String subject;
  final String body;

  const MailboxMessage({
    required this.id,
    this.from = '',
    this.subject = '',
    this.body = '',
  });

  /// Lenient parse of a tool result. Null when there is no usable id.
  static MailboxMessage? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String && id is! int) return null;
    final text = id.toString().trim();
    if (text.isEmpty) return null;
    String field(String key) {
      final v = raw[key];
      return v is String ? v : '';
    }

    return MailboxMessage(
      id: text,
      from: field('from'),
      subject: field('subject'),
      body: field('body').isNotEmpty ? field('body') : field('snippet'),
    );
  }
}

class TriageClassification {
  final TriageCategory category;
  final TriageSource source;

  const TriageClassification(this.category, this.source);
}

/// One triage decision. Carries a hash of the message id, never the id,
/// subject, sender or body.
class TriageDecision {
  /// Hex SHA-256 of the provider message id.
  final String messageIdHash;
  final TriageCategory category;
  final TriageSource source;
  final String accountAlias;

  const TriageDecision({
    required this.messageIdHash,
    required this.category,
    required this.source,
    required this.accountAlias,
  });

  /// First 8 characters, enough to find the row in the audit log.
  String get shortRef => messageIdHash.substring(0, 8);

  static String hashMessageId(String id) =>
      sha256.convert(utf8.encode(id)).toString();
}

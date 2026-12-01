/// Classifiers for email triage (#1281): a local model on loopback, with a
/// deterministic keyword fallback.
library;

import '../../services/bookkeeping/local_category_model.dart';
import 'email_triage_models.dart';

abstract class EmailTriageClassifier {
  /// Called once per run, before the first message.
  Future<void> prepare();

  /// Never throws. Messages are classified one at a time.
  Future<TriageClassification> classify(MailboxMessage message);
}

/// Deterministic keyword rules. English and French. Spam wins over urgent
/// (a "final notice: you have won" message is spam); anything else is routine.
class KeywordRuleClassifier implements EmailTriageClassifier {
  const KeywordRuleClassifier();

  static const List<String> _spamStrong = [
    'you have won',
    'you won',
    'lottery',
    'free gift',
    'vous avez gagné',
    'loterie',
    'cadeau gratuit',
    'crypto giveaway',
    'viagra',
    '100% free',
  ];

  /// Common in legitimate bulk mail too: two of them are needed.
  static const List<String> _spamWeak = [
    'unsubscribe',
    'click here',
    'limited time',
    'act now',
    'désabonner',
    'cliquez ici',
    'offre limitée',
  ];

  static const List<String> _urgent = [
    'urgent',
    'asap',
    'immediately',
    'action required',
    'deadline',
    'overdue',
    'past due',
    'final notice',
    'time sensitive',
    'emergency',
    'dès que possible',
    'immédiatement',
    'action requise',
    'date limite',
    'échéance',
    'avis final',
  ];

  @override
  Future<void> prepare() async {}

  @override
  Future<TriageClassification> classify(MailboxMessage message) async =>
      classifyNow(message);

  TriageClassification classifyNow(MailboxMessage message) {
    final text = '${message.subject}\n${message.body}'.toLowerCase();
    bool has(String k) => text.contains(k);
    final weak = _spamWeak.where(has).length;
    if (_spamStrong.any(has) || weak >= 2) {
      return const TriageClassification(
        TriageCategory.spam,
        TriageSource.rules,
      );
    }
    if (_urgent.any(has)) {
      return const TriageClassification(
        TriageCategory.urgent,
        TriageSource.rules,
      );
    }
    return const TriageClassification(
      TriageCategory.routine,
      TriageSource.rules,
    );
  }
}

/// Prompt for the local model. Only the sender, the subject and a clipped
/// body go to it, and the model is on loopback.
String buildTriagePrompt(MailboxMessage m) {
  String clip(String s, int max) {
    final one = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return one.length <= max ? one : one.substring(0, max);
  }

  return (StringBuffer()
        ..writeln('Classify this email as urgent, routine or spam.')
        ..writeln('From: ${clip(m.from, 120)}')
        ..writeln('Subject: ${clip(m.subject, 200)}')
        ..writeln('Body: ${clip(m.body, 600)}')
        ..writeln('Answer with exactly one word: urgent, routine or spam.'))
      .toString();
}

/// The category that is the model's whole answer, or null. Extra words or an
/// unknown word are rejected, never guessed.
TriageCategory? parseTriageAnswer(String? answer) {
  if (answer == null) return null;
  final word = answer.trim().toLowerCase().replaceAll(
    RegExp(r'^["\x27`]+|["\x27`.!]+$'),
    '',
  );
  for (final c in TriageCategory.values) {
    if (c.name == word) return c;
  }
  return null;
}

/// Asks a [LocalCategoryModel] (loopback only, one request at a time) and
/// falls back to [fallback] when the model is unavailable, silent or gives an
/// answer that is not exactly one category.
class ModelEmailTriageClassifier implements EmailTriageClassifier {
  ModelEmailTriageClassifier({
    required this.model,
    this.fallback = const KeywordRuleClassifier(),
  });

  final LocalCategoryModel model;
  final KeywordRuleClassifier fallback;
  bool _available = false;

  @override
  Future<void> prepare() async {
    try {
      _available = await model.isAvailable();
    } catch (_) {
      _available = false;
    }
  }

  @override
  Future<TriageClassification> classify(MailboxMessage message) async {
    if (_available) {
      try {
        final category = parseTriageAnswer(
          await model.complete(buildTriagePrompt(message)),
        );
        if (category != null) {
          return TriageClassification(category, TriageSource.model);
        }
      } catch (_) {
        // Fall through to the rules.
      }
    }
    return fallback.classifyNow(message);
  }
}

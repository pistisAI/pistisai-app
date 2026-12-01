/// Optional Slack notification for email triage decisions (#1281).
///
/// Off by default. Nothing is read from storage into a request, and no request
/// is made, unless a person turned the setting on and saved an incoming
/// webhook URL. The only host ever contacted is `hooks.slack.com` over https.
/// The webhook URL is a secret: it is kept in secure storage and never
/// logged, returned in a result, or put in an audit row.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../l10n/app_localizations.dart';
import 'email_triage_models.dart';

/// The only host a webhook may point to.
const String slackWebhookHost = 'hooks.slack.com';

/// A validated Slack incoming webhook, or null.
///
/// Accepts only `https://hooks.slack.com/services/...` with no credentials,
/// port, query or fragment.
Uri? parseSlackWebhookUrl(String? input) {
  final text = input?.trim();
  if (text == null || text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null) return null;
  if (uri.scheme != 'https' ||
      uri.host != slackWebhookHost ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final segments = uri.pathSegments;
  if (segments.length < 4 ||
      segments.first != 'services' ||
      segments.any((s) => s.isEmpty)) {
    return null;
  }
  return uri;
}

/// Where the opt-in and the webhook URL are kept.
abstract class SlackTriageSettingsStore {
  Future<bool> readEnabled();

  /// The saved webhook URL, unvalidated. Treat as a secret.
  Future<String?> readWebhook();

  /// Return false when the value could not be saved.
  Future<bool> writeEnabled(bool enabled);

  /// A null value removes the webhook and turns the setting off.
  Future<bool> writeWebhook(String? url);
}

/// Secure-storage implementation. Every failure reads as "off, no webhook" and
/// writes report false, so the screen never shows a state that was not saved.
class SecureSlackTriageSettingsStore implements SlackTriageSettingsStore {
  SecureSlackTriageSettingsStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String enabledKey = 'email_triage_slack_enabled';
  static const String webhookKey = 'email_triage_slack_webhook';

  final FlutterSecureStorage _storage;

  @override
  Future<bool> readEnabled() async {
    try {
      return await _storage.read(key: enabledKey) == 'true';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> readWebhook() async {
    try {
      return await _storage.read(key: webhookKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> writeEnabled(bool enabled) async {
    try {
      await _storage.write(key: enabledKey, value: enabled ? 'true' : 'false');
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> writeWebhook(String? url) async {
    try {
      if (url == null) {
        await _storage.write(key: enabledKey, value: 'false');
        await _storage.delete(key: webhookKey);
      } else {
        await _storage.write(key: webhookKey, value: url);
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// The exact text posted to Slack for [decision]. The settings preview shows
/// this same text for a sample decision.
String slackTriageText(TriageDecision decision, AppLocalizations l10n) {
  final category = switch (decision.category) {
    TriageCategory.urgent => l10n.emailTriageCategoryUrgent,
    TriageCategory.routine => l10n.emailTriageCategoryRoutine,
    TriageCategory.spam => l10n.emailTriageCategorySpam,
  };
  final source = switch (decision.source) {
    TriageSource.model => l10n.emailTriageSourceModel,
    TriageSource.rules => l10n.emailTriageSourceRules,
  };
  return l10n.emailTriageSlackText(category, source, decision.shortRef);
}

enum SlackNotifyStatus { disabled, notConfigured, sent, failed }

class SlackTriageNotifier {
  SlackTriageNotifier({
    required this.store,
    required this.formatText,
    this.client,
    this.timeout = const Duration(seconds: 10),
  });

  final SlackTriageSettingsStore store;

  /// Builds the posted text from a decision (see [slackTriageText]).
  final String Function(TriageDecision decision) formatText;

  /// Injected in tests. When null a client is created per post and closed.
  final http.Client? client;
  final Duration timeout;

  /// Post one decision. When the setting is off, nothing is read except the
  /// flag and nothing leaves the device.
  Future<SlackNotifyStatus> notify(TriageDecision decision) async {
    if (!await store.readEnabled()) return SlackNotifyStatus.disabled;
    final webhook = parseSlackWebhookUrl(await store.readWebhook());
    if (webhook == null) return SlackNotifyStatus.notConfigured;
    final http.Client poster = client ?? http.Client();
    try {
      final request = http.Request('POST', webhook)
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(<String, String>{'text': formatText(decision)});
      final response = await http.Response.fromStream(
        await poster.send(request).timeout(timeout),
      ).timeout(timeout);
      return response.statusCode >= 200 && response.statusCode < 300
          ? SlackNotifyStatus.sent
          : SlackNotifyStatus.failed;
    } catch (_) {
      // Never include the error: it can contain the webhook URL.
      return SlackNotifyStatus.failed;
    } finally {
      if (client == null) poster.close();
    }
  }
}

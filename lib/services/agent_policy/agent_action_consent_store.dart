import 'dart:convert';
import 'dart:io';

/// Consent for the irreversible categories the agent may not perform without
/// an explicit, person-made decision: sending messages, moving money, and
/// deleting data (audit pass 1, PAI-PLUGIN-CRITICAL-ACTIONS-NOT-GATED).
///
/// This lives in the **app's** support directory, not under `HERMES_HOME`,
/// because the agent must not be able to write the state that decides what the
/// agent may do (PAI-PLUGIN-CONSENT-STATE-AGENT-WRITABLE). Everything is off by
/// default, and anything unreadable, malformed or unknown-version is off.
class AgentActionConsent {
  const AgentActionConsent({
    this.emailSend = false,
    this.payment = false,
    this.delete_ = false,
  });

  static const AgentActionConsent off = AgentActionConsent();

  /// Keys are the wire names the plugin asks for.
  static const String emailSendKey = 'email_send';
  static const String paymentKey = 'payment';
  static const String deleteKey = 'delete';

  final bool emailSend;
  final bool payment;
  final bool delete_;

  bool allows(String key) => switch (key) {
        emailSendKey => emailSend,
        paymentKey => payment,
        deleteKey => delete_,
        _ => false,
      };

  AgentActionConsent copyWith({
    bool? emailSend,
    bool? payment,
    bool? delete_,
  }) =>
      AgentActionConsent(
        emailSend: emailSend ?? this.emailSend,
        payment: payment ?? this.payment,
        delete_: delete_ ?? this.delete_,
      );

  @override
  bool operator ==(Object other) =>
      other is AgentActionConsent &&
      other.emailSend == emailSend &&
      other.payment == payment &&
      other.delete_ == delete_;

  @override
  int get hashCode => Object.hash(emailSend, payment, delete_);
}

abstract class AgentActionConsentStore {
  Future<AgentActionConsent> read();
  Future<void> write(AgentActionConsent consent);
}

/// `<app support>/agent-policy/consent.json`:
/// `{"version":1,"email_send":b,"payment":b,"delete":b,"updated_at":"..."}`.
class FileAgentActionConsentStore implements AgentActionConsentStore {
  FileAgentActionConsentStore({required this.supportDir});

  static const String directoryName = 'agent-policy';
  static const String fileName = 'consent.json';
  static const int version = 1;

  final Future<String?> Function() supportDir;

  Future<File?> _file() async {
    try {
      final dir = await supportDir();
      if (dir == null || dir.trim().isEmpty) return null;
      final sep = Platform.pathSeparator;
      return File('${dir.trim()}$sep$directoryName$sep$fileName');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<AgentActionConsent> read() async {
    final file = await _file();
    if (file == null) return AgentActionConsent.off;
    try {
      return parse(await file.readAsString());
    } catch (_) {
      return AgentActionConsent.off;
    }
  }

  /// Strict parser, public for tests. Anything unexpected is off.
  static AgentActionConsent parse(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map) return AgentActionConsent.off;
      if (decoded['version'] != version) return AgentActionConsent.off;
      final values = <bool>[];
      for (final key in const <String>[
        AgentActionConsent.emailSendKey,
        AgentActionConsent.paymentKey,
        AgentActionConsent.deleteKey,
      ]) {
        final value = decoded[key];
        if (value is! bool) return AgentActionConsent.off;
        values.add(value);
      }
      return AgentActionConsent(
        emailSend: values[0],
        payment: values[1],
        delete_: values[2],
      );
    } catch (_) {
      return AgentActionConsent.off;
    }
  }

  @override
  Future<void> write(AgentActionConsent consent) async {
    final file = await _file();
    if (file == null) {
      throw const FileSystemException('no app support directory for consent');
    }
    await file.parent.create(recursive: true);
    await file.writeAsString(
      jsonEncode(<String, Object>{
        'version': version,
        AgentActionConsent.emailSendKey: consent.emailSend,
        AgentActionConsent.paymentKey: consent.payment,
        AgentActionConsent.deleteKey: consent.delete_,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }),
      flush: true,
    );
    if (await read() != consent) {
      throw const FileSystemException('consent read-back did not match');
    }
  }
}

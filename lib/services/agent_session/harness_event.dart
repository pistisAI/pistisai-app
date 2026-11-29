import 'package:flutter/foundation.dart';

/// Who wrote a [HarnessMessage].
enum HarnessRole { user, assistant, system, tool }

/// One message of a channel's history as a harness reports it.
@immutable
class HarnessMessage {
  HarnessMessage({
    required this.id,
    required this.role,
    required this.content,
    required DateTime createdAt,
  }) : createdAt = createdAt.toUtc();

  /// Id given by the harness; unique within one channel.
  final String id;
  final HarnessRole role;
  final String content;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is HarnessMessage &&
      other.id == id &&
      other.role == role &&
      other.content == content &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, role, content, createdAt);
}

/// A typed event a harness adapter emits for one channel (#1066, #1068).
///
/// Adapters translate their runtime's own wire format into these, so the chat
/// layer does not depend on any one harness.
@immutable
sealed class HarnessEvent {
  const HarnessEvent({required this.channelId});

  final String channelId;
}

/// A piece of assistant text that is still being written.
final class HarnessDelta extends HarnessEvent {
  const HarnessDelta({
    required super.channelId,
    required this.messageId,
    required this.text,
  });

  final String messageId;

  /// Only the new text, not the whole message so far.
  final String text;
}

/// A message is complete and can be stored as final.
final class HarnessMessageCompleted extends HarnessEvent {
  const HarnessMessageCompleted({
    required super.channelId,
    required this.message,
  });

  final HarnessMessage message;
}

/// The agent started a tool call.
final class HarnessToolStarted extends HarnessEvent {
  const HarnessToolStarted({
    required super.channelId,
    required this.toolCallId,
    required this.toolName,
  });

  final String toolCallId;
  final String toolName;
}

/// A tool call ended, successfully or not.
final class HarnessToolFinished extends HarnessEvent {
  const HarnessToolFinished({
    required super.channelId,
    required this.toolCallId,
    required this.toolName,
    this.failed = false,
  });

  final String toolCallId;
  final String toolName;
  final bool failed;
}

/// The harness paused a tool call and waits for a person to approve or deny
/// it (#1188). Nothing runs until [HarnessAdapter.respondToApproval] answers
/// or the run ends.
///
/// Hermes puts no structured tool name or arguments on the wire. For a call
/// the Pistisai plugin escalated, [command] is the tool name in angle
/// brackets followed by "(plugin approval rule)", and [description] starts
/// with `[category]`; [toolName] and [categorySlug] read those and are null
/// when the payload has another shape.
final class HarnessApprovalRequested extends HarnessEvent {
  const HarnessApprovalRequested({
    required super.channelId,
    required this.runId,
    required this.requestId,
    this.command = '',
    this.description = '',
    this.choices = const <String>[],
    this.attended = true,
  });

  /// Run the request belongs to; the response goes to `/v1/runs/{runId}/approval`.
  final String runId;

  /// Id of this one request. Several can be pending in a run.
  final String requestId;

  /// What Hermes calls the flagged action (already redacted by Hermes).
  final String command;

  /// Why approval is needed (already redacted by Hermes).
  final String description;

  /// Answers Hermes accepts: `once`, `deny`, and possibly `session`/`always`.
  /// The app only ever sends `once` or `deny`.
  final List<String> choices;

  /// True when a person is in this chat (every run this app starts). Hermes
  /// sends nothing that says otherwise today; the app records "interactive"
  /// for every request until it starts unattended runs.
  final bool attended;

  static final RegExp _pluginLabel =
      RegExp(r'^<([^<>\s]{1,128})> \(plugin approval rule\)$');
  static final RegExp _categoryPrefix =
      RegExp(r'^\[(shell|file_write|email_send|payment|delete)\]\s*(.*)$',
          dotAll: true);

  /// Tool name of a call the Pistisai plugin escalated; null otherwise.
  String? get toolName => _pluginLabel.firstMatch(command.trim())?.group(1);

  /// Category the plugin gave the call (`shell`, `file_write`, `email_send`,
  /// `payment`, `delete`); null when the description carries none.
  String? get categorySlug =>
      _categoryPrefix.firstMatch(description.trim())?.group(1);

  /// The description without the category prefix.
  String get preview {
    final match = _categoryPrefix.firstMatch(description.trim());
    return (match?.group(2) ?? description).trim();
  }

  /// True when the app can say what is being approved: a plugin call with a
  /// tool name and category, or a plain command Hermes flagged itself.
  bool get describesAction =>
      (toolName != null && categorySlug != null) ||
      (toolName == null && command.trim().isNotEmpty);

  /// The app can only answer once or deny. A request without `once` among its
  /// choices cannot be approved from here.
  bool get canApproveOnce => choices.contains('once');
}

/// Why a harness could not do what was asked. A stable code, not text: the UI
/// maps it to a localized string (`harnessErrorText` in
/// `lib/utils/harness_error_text.dart`), so services never carry user-facing wording.
enum HarnessErrorCode {
  /// The runtime did not open a session for the channel.
  sessionNotOpened,

  /// The runtime did not accept the turn.
  turnNotAccepted,

  /// The runtime sent an approval request the app could not read (no run id
  /// or request id), so nothing was approved and the action did not run.
  approvalUnreadable,

  /// Any other failure; see [HarnessError.message] for the runtime's detail.
  unknown,
}

/// The runtime ended the turn because it was stopped (by
/// [HarnessAdapter.cancelTurn] or from elsewhere). Not an error: the text
/// already received stays valid.
final class HarnessCancelled extends HarnessEvent {
  const HarnessCancelled({required super.channelId});
}

/// The harness could not do what was asked.
final class HarnessError extends HarnessEvent {
  const HarnessError({
    required super.channelId,
    this.code = HarnessErrorCode.unknown,
    this.message,
    this.retryable = false,
  });

  /// What went wrong, as a stable code for the UI to localize.
  final HarnessErrorCode code;

  /// Detail from the runtime, for logs and diagnostics. Not localized; show
  /// [code] to the user instead.
  final String? message;
  final bool retryable;
}

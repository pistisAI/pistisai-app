import 'harness_event.dart';

/// Receives the approval requests a harness raises while a turn runs (#1188).
///
/// The chat layer implements it with the approval gate, so a person decides.
/// A harness service with no sink denies every request.
abstract interface class HarnessApprovalSink {
  /// A tool call is paused until the person answers. The implementation
  /// answers the harness itself; it must not complete before it has.
  Future<void> onApprovalRequested(HarnessApprovalRequested request);

  /// The turn on [channelId] ended (reply, error, or the stream closed).
  /// Requests still waiting can no longer be answered.
  void onRunEnded(String channelId);
}

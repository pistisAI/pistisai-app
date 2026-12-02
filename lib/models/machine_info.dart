/// What the IT section may show about this machine (#1122, owner decisions
/// Q65 and Q67): a user label, the hub role and a health state. It never
/// carries an address (no IP, MAC, host name or port).
enum MachineRole { hub }

enum MachineHealth { running, stopped, unknown }

class MachineInfo {
  /// Name the user gave this machine, or null when none is set.
  final String? label;

  /// Null when this build cannot say what role the machine has.
  final MachineRole? role;
  final MachineHealth health;

  const MachineInfo({
    this.label,
    this.role,
    this.health = MachineHealth.unknown,
  });
}

/// Why a machine label was refused.
enum MachineLabelError { empty, tooLong, looksLikeAddress }

/// Validation for the user-typed machine label. A label is shown on screen,
/// so anything that reads as a network address is refused (Q65).
class MachineLabel {
  static const int maxLength = 40;

  static final List<RegExp> _addressPatterns = [
    // IPv4
    RegExp(r'\b\d{1,3}(\.\d{1,3}){3}\b'),
    // MAC
    RegExp(r'\b[0-9a-f]{2}([:-][0-9a-f]{2}){5}\b', caseSensitive: false),
    // IPv6 (two or more colons between hex groups)
    RegExp(r'[0-9a-f]{0,4}(:[0-9a-f]{0,4}){2,}', caseSensitive: false),
    // Scheme or host:port
    RegExp(r'://'),
    RegExp(r'[a-z0-9.-]+:\d{2,5}\b', caseSensitive: false),
    // Dotted host name
    RegExp(r'\b[a-z0-9-]+(\.[a-z0-9-]+)+\b', caseSensitive: false),
    RegExp(r'\blocalhost\b', caseSensitive: false),
  ];

  /// True when [text] contains something that reads as an address.
  static bool looksLikeAddress(String text) =>
      _addressPatterns.any((p) => p.hasMatch(text));

  /// Returns the reason [raw] cannot be a label, or null when it is fine.
  static MachineLabelError? validate(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return MachineLabelError.empty;
    if (text.length > maxLength) return MachineLabelError.tooLong;
    if (looksLikeAddress(text)) return MachineLabelError.looksLikeAddress;
    return null;
  }
}

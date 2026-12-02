/// Which IMAP accounts exist on this device (#1124).
///
/// The runtime stores one account record and one credential per account id.
/// This index only lists the ids, so the app can show several mailboxes and
/// count them against the limit. It holds no host, address or password.
library;

/// An id list. `null` from [read] means the index was never written, which is
/// how a device that only has the single mailbox from the first IMAP release
/// is recognized and migrated.
abstract class ImapAccountIndex {
  Future<List<String>?> read();
  Future<void> write(List<String> accountIds);
}

class InMemoryImapAccountIndex implements ImapAccountIndex {
  InMemoryImapAccountIndex([List<String>? initial])
      : _ids = initial == null ? null : List.of(initial);

  List<String>? _ids;

  @override
  Future<List<String>?> read() async => _ids == null ? null : List.of(_ids!);

  @override
  Future<void> write(List<String> accountIds) async =>
      _ids = List.of(accountIds);
}

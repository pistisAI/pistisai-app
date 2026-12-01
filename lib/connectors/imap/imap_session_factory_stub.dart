import 'imap_connection_settings.dart';
import 'imap_mail_session.dart';

ImapMailSession createPlatformImapSession() => _UnavailableImapSession();

class _UnavailableImapSession implements ImapMailSession {
  @override
  Future<void> open(ImapConnectionSettings settings) =>
      Future.error(const ImapSessionException(ImapFailure.unreachable));

  @override
  Future<List<String>> listRecent(int limit) =>
      Future.error(const ImapSessionException(ImapFailure.unreachable));

  @override
  Future<ImapMessageContent> read(String id) =>
      Future.error(const ImapSessionException(ImapFailure.unreachable));

  @override
  Future<void> close() async {}
}

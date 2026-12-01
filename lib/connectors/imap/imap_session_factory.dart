import 'imap_mail_session.dart';
import 'imap_session_factory_stub.dart'
    if (dart.library.io) 'imap_session_factory_io.dart'
    as platform;

/// The real session for this platform. On web there is none: IMAP needs a
/// raw TCP socket, which a browser cannot open, so this returns a session
/// that always fails with [ImapFailure.unreachable].
ImapMailSession createPlatformImapSession() =>
    platform.createPlatformImapSession();

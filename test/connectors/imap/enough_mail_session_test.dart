import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/imap/enough_mail_session.dart';
import 'package:pistisai/connectors/imap/imap_connection_settings.dart';
import 'package:pistisai/connectors/imap/imap_mail_session.dart';

import 'fake_imap_server.dart';

ImapConnectionSettings _loopback(
  int port, {
  String password = 'app-password-123',
}) => ImapConnectionSettings(
  host: '127.0.0.1',
  port: port,
  username: 'me@example.com',
  password: password,
  security: ImapSecurity.none,
);

void main() {
  late FakeImapServer server;

  setUp(() async {
    server = await FakeImapServer.start(
      messages: {
        1: sampleMessage(subject: 'First'),
        2: sampleMessage(subject: 'Second', body: 'Second body\r\n'),
        3: sampleMessage(subject: 'Third', body: 'Third body\r\n'),
      },
    );
  });

  tearDown(() => server.stop());

  test('opens read-only, lists newest first, reads a message', () async {
    final session = EnoughMailSession();
    await session.open(_loopback(server.port));

    final ids = await session.listRecent(2);
    expect(ids, ['7-3', '7-2']);

    final message = await session.read('7-2');
    expect(message.id, '7-2');
    expect(message.from, 'Alex Example <alex@example.com>');
    expect(message.subject, 'Second');
    expect(message.body, 'Second body');
    await session.close();

    final all = server.commands.join('\n').toUpperCase();
    expect(all, contains('EXAMINE'));
    expect(all, isNot(contains('SELECT')));
    expect(all, contains('BODY.PEEK[]'));
    expect(RegExp(r'(^|\s)BODY\[\]').hasMatch(all), isFalse);
    for (final forbidden in [
      'STORE',
      'APPEND',
      'EXPUNGE',
      'COPY',
      'DELETE',
      'CREATE',
      'RENAME',
      'MOVE',
    ]) {
      expect(all, isNot(contains(forbidden)), reason: forbidden);
    }
    expect(server.commands, contains('LOGOUT'));
  });

  test('an id from another UIDVALIDITY is not found', () async {
    final session = EnoughMailSession();
    await session.open(_loopback(server.port));
    await expectLater(
      session.read('99-2'),
      throwsA(
        isA<ImapSessionException>().having(
          (e) => e.failure,
          'failure',
          ImapFailure.notFound,
        ),
      ),
    );
    await expectLater(
      session.read('garbage'),
      throwsA(isA<ImapSessionException>()),
    );
    await session.close();
  });

  test('a wrong password is authFailed and the error has no secret', () async {
    server.rejectLogin = true;
    final session = EnoughMailSession();
    Object? caught;
    try {
      await session.open(_loopback(server.port, password: 'hunter2-secret'));
    } catch (error) {
      caught = error;
    }
    expect(caught, isA<ImapSessionException>());
    expect((caught! as ImapSessionException).failure, ImapFailure.authFailed);
    expect(caught.toString(), isNot(contains('hunter2-secret')));
    expect(caught.toString(), isNot(contains('me@example.com')));
  });

  test(
    'plaintext to a non-loopback host is refused before any network',
    () async {
      final session = EnoughMailSession();
      await expectLater(
        session.open(
          const ImapConnectionSettings(
            host: 'mail.example.com',
            port: 143,
            username: 'me@example.com',
            password: 'x',
            security: ImapSecurity.none,
          ),
        ),
        throwsA(
          isA<ImapSessionException>().having(
            (e) => e.failure,
            'failure',
            ImapFailure.invalidSettings,
          ),
        ),
      );
    },
  );

  test('a server that never greets times out', () async {
    server.silentGreeting = true;
    final session = EnoughMailSession(
      connectTimeout: const Duration(milliseconds: 300),
    );
    await expectLater(
      session.open(_loopback(server.port)),
      throwsA(
        isA<ImapSessionException>().having(
          (e) => e.failure,
          'failure',
          ImapFailure.timeout,
        ),
      ),
    );
  });

  test('an unreachable port is reported as unreachable', () async {
    final probe = await FakeImapServer.start();
    final port = probe.port;
    await probe.stop();
    final session = EnoughMailSession();
    await expectLater(
      session.open(_loopback(port)),
      throwsA(
        isA<ImapSessionException>().having(
          (e) => e.failure,
          'failure',
          ImapFailure.unreachable,
        ),
      ),
    );
  });

  test('TLS to a server that does not speak TLS fails closed', () async {
    final session = EnoughMailSession(
      connectTimeout: const Duration(seconds: 2),
    );
    await expectLater(
      session.open(
        ImapConnectionSettings(
          host: '127.0.0.1',
          port: server.port,
          username: 'me@example.com',
          password: 'x',
        ),
      ),
      throwsA(isA<ImapSessionException>()),
    );
    expect(server.commands, isNot(contains('LOGIN')));
  });

  test('STARTTLS the server refuses: the login is never sent', () async {
    final session = EnoughMailSession();
    await expectLater(
      session.open(
        ImapConnectionSettings(
          host: '127.0.0.1',
          port: server.port,
          username: 'me@example.com',
          password: 'never-sent-password',
          security: ImapSecurity.startTls,
        ),
      ),
      throwsA(isA<ImapSessionException>()),
    );
    expect(
      server.commands.where((c) => c.toUpperCase() == 'STARTTLS'),
      isNotEmpty,
    );
    expect(server.commands, isNot(contains('LOGIN')));
    expect(server.lastLoginLine, isNull);
  });
}

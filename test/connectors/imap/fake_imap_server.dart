import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A tiny IMAP server on loopback for tests. It answers just enough of the
/// protocol for the connector and records every command line it receives, so
/// a test can assert what the client did (and did not) ask for.
class FakeImapServer {
  FakeImapServer._(this._server, this.messages, this.uidValidity);

  final ServerSocket _server;
  final Map<int, String> messages;
  final int uidValidity;

  /// Every command line received, with the tag removed and LOGIN arguments
  /// replaced so the log itself never holds the password.
  final List<String> commands = [];

  /// Raw LOGIN line, kept apart for assertions about what was sent.
  String? lastLoginLine;

  bool rejectLogin = false;
  bool silentGreeting = false;
  final List<Socket> _clients = [];

  int get port => _server.port;

  static Future<FakeImapServer> start({
    Map<int, String>? messages,
    int uidValidity = 7,
  }) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final fake = FakeImapServer._(server, messages ?? {}, uidValidity);
    server.listen(fake._onClient);
    return fake;
  }

  Future<void> stop() async {
    for (final client in _clients) {
      client.destroy();
    }
    await _server.close();
  }

  void _onClient(Socket socket) {
    _clients.add(socket);
    if (!silentGreeting) {
      socket.write('* OK [CAPABILITY IMAP4rev1 UIDPLUS] ready\r\n');
    }
    final buffer = StringBuffer();
    socket.listen(
      (data) {
        buffer.write(utf8.decode(data, allowMalformed: true));
        var text = buffer.toString();
        int index;
        while ((index = text.indexOf('\r\n')) >= 0) {
          final line = text.substring(0, index);
          text = text.substring(index + 2);
          _handle(socket, line);
        }
        buffer
          ..clear()
          ..write(text);
      },
      onError: (_) {},
      onDone: () {},
    );
  }

  void _handle(Socket socket, String line) {
    final space = line.indexOf(' ');
    if (space < 0) return;
    final tag = line.substring(0, space);
    final rest = line.substring(space + 1);
    final upper = rest.toUpperCase();
    if (upper.startsWith('LOGIN ')) {
      lastLoginLine = rest;
      commands.add('LOGIN');
      if (rejectLogin) {
        socket.write('$tag NO [AUTHENTICATIONFAILED] invalid credentials\r\n');
      } else {
        socket.write('$tag OK [CAPABILITY IMAP4rev1 UIDPLUS] logged in\r\n');
      }
      return;
    }
    commands.add(rest);
    if (upper.startsWith('CAPABILITY')) {
      socket.write('* CAPABILITY IMAP4rev1 UIDPLUS\r\n$tag OK done\r\n');
    } else if (upper.startsWith('EXAMINE') || upper.startsWith('SELECT')) {
      final ro = upper.startsWith('EXAMINE') ? 'READ-ONLY' : 'READ-WRITE';
      socket.write(
        '* ${messages.length} EXISTS\r\n'
        '* 0 RECENT\r\n'
        '* OK [UIDVALIDITY $uidValidity] ok\r\n'
        '* OK [UIDNEXT ${messages.length + 1}] ok\r\n'
        '* FLAGS (\\Seen \\Answered \\Flagged \\Deleted \\Draft)\r\n'
        '$tag OK [$ro] done\r\n',
      );
    } else if (upper.startsWith('UID SEARCH')) {
      final uids = messages.keys.toList()..sort();
      socket.write('* SEARCH ${uids.join(' ')}\r\n$tag OK done\r\n');
    } else if (upper.startsWith('UID FETCH')) {
      _fetch(socket, tag, rest);
    } else if (upper.startsWith('LOGOUT')) {
      socket.write('* BYE bye\r\n$tag OK done\r\n');
      socket.flush().then((_) => socket.close());
    } else {
      socket.write('$tag BAD unsupported\r\n');
    }
  }

  void _fetch(Socket socket, String tag, String rest) {
    final match = RegExp(
      r'UID FETCH (\d+) \((.*)\)',
      caseSensitive: false,
    ).firstMatch(rest);
    final uid = match == null ? null : int.parse(match.group(1)!);
    final raw = uid == null ? null : messages[uid];
    if (raw == null) {
      socket.write('$tag OK done\r\n');
      return;
    }
    final seq = messages.keys.toList()..sort();
    final n = seq.indexOf(uid!) + 1;
    final items = match!.group(2)!.toUpperCase();
    final bytes = utf8.encode(raw);
    if (items.contains('BODY.PEEK[]') || items.contains('BODY[]')) {
      socket.write('* $n FETCH (UID $uid BODY[] {${bytes.length}}\r\n');
      socket.add(bytes);
      socket.write(')\r\n$tag OK done\r\n');
    } else {
      socket.write(
        '* $n FETCH (UID $uid RFC822.SIZE ${bytes.length})\r\n$tag OK done\r\n',
      );
    }
  }
}

String sampleMessage({
  String from = 'Alex Example <alex@example.com>',
  String subject = 'Quarterly invoice',
  String body = 'Hello,\r\nPlease find the invoice attached.\r\n',
}) =>
    'From: $from\r\n'
    'To: me@example.com\r\n'
    'Subject: $subject\r\n'
    'Date: Mon, 1 Dec 2026 10:00:00 +0000\r\n'
    'Message-ID: <1@example.com>\r\n'
    'MIME-Version: 1.0\r\n'
    'Content-Type: text/plain; charset=utf-8\r\n'
    '\r\n'
    '$body';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'tailscale_dns_name.dart';

const Duration _commandTimeout = Duration(seconds: 3);
const Duration _localApiTimeout = Duration(seconds: 3);

/// Where `tailscaled` serves its LocalAPI on Linux. The TCP port below is only
/// open on Windows and macOS: on Linux the daemon exposes a unix socket and
/// nothing else, so an HTTP call to 127.0.0.1:41112 always refuses (#1569).
const String _linuxSocketPath = '/var/run/tailscale/tailscaled.sock';
const int _localApiPort = 41112;

/// Absolute paths are tried because a desktop app launched from a window
/// manager rarely inherits `/usr/sbin` in `PATH`.
const List<String> _commandCandidates = <String>[
  'tailscale',
  '/usr/bin/tailscale',
  '/usr/sbin/tailscale',
  '/usr/local/bin/tailscale',
  '/opt/homebrew/bin/tailscale',
  '/Applications/Tailscale.app/Contents/MacOS/Tailscale',
];

/// The local `tailscale status --json`, then the daemon's local API.
Future<String?> detectLocalMagicDnsName() async {
  for (final executable in _commandCandidates) {
    final status = await _statusFromCommand(executable);
    // Any answer comes from the same daemon, so a payload without the name is
    // final: no other path will have one.
    if (status != null) return magicDnsNameFromStatus(status);
  }
  final status = await _statusFromLocalApi();
  return status == null ? null : magicDnsNameFromStatus(status);
}

Future<Map<String, dynamic>?> _statusFromCommand(String executable) async {
  try {
    final result = await Process.run(
      executable,
      <String>['status', '--json'],
    ).timeout(_commandTimeout);
    if (result.exitCode != 0) return null;
    return _decode(result.stdout.toString());
  } catch (_) {
    // Missing binary, no permission, timeout: try the next avenue.
    return null;
  }
}

Future<Map<String, dynamic>?> _statusFromLocalApi() async {
  final body = Platform.isLinux
      ? await tailscaleStatusOverUnixSocket(_linuxSocketPath)
      : await _tcpGet(_localApiPort);
  return body == null ? null : _decode(body);
}

Map<String, dynamic>? _decode(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

Future<String?> _tcpGet(int port) async {
  final client = HttpClient()..connectionTimeout = _localApiTimeout;
  try {
    final request = await client
        .getUrl(Uri.parse('http://127.0.0.1:$port/localapi/v0/status'))
        .timeout(_localApiTimeout);
    // The LocalAPI refuses a request that does not name the host it serves.
    request.headers.set('LocalAPI-Host', '127.0.0.1:$port');
    final response = await request.close().timeout(_localApiTimeout);
    if (response.statusCode != 200) return null;
    return await response.transform(utf8.decoder).join().timeout(
          _localApiTimeout,
        );
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// A minimal HTTP/1.1 GET over the daemon's unix socket, since `package:http`
/// cannot dial one. Returns the raw body, or null on any failure.
///
/// The daemon rejects a request that does not name the host it serves, so the
/// `LocalAPI-Host` header is required, not decorative.
Future<String?> tailscaleStatusOverUnixSocket(String socketPath) async {
  Socket? socket;
  try {
    socket = await Socket.connect(
      InternetAddress(socketPath, type: InternetAddressType.unix),
      0,
      timeout: _localApiTimeout,
    );
    socket.add(
      utf8.encode(
        'GET /localapi/v0/status HTTP/1.1\r\n'
        'Host: local-tailscaled.sock\r\n'
        'LocalAPI-Host: local-tailscaled.sock\r\n'
        'Connection: close\r\n\r\n',
      ),
    );
    await socket.flush();

    final buffer = BytesBuilder(copy: false);
    final done = Completer<void>();
    socket.listen(
      buffer.add,
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      onError: (Object _) {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: false,
    );
    // A daemon that ignores `Connection: close` would otherwise hang here.
    await done.future.timeout(_localApiTimeout, onTimeout: () {});
    return _bodyOf(utf8.decode(buffer.takeBytes(), allowMalformed: true));
  } catch (_) {
    return null;
  } finally {
    socket?.destroy();
  }
}

/// The body of a raw HTTP response, or null unless the status line is 200.
String? _bodyOf(String raw) {
  final separator = raw.indexOf('\r\n\r\n');
  if (separator < 0) return null;
  if (!raw.substring(0, raw.indexOf('\r\n')).contains(' 200')) return null;
  return raw.substring(separator + 4);
}

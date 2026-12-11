@TestOn('linux || mac-os')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/tailscale_dns_name_io.dart';

/// Serves one raw HTTP response on [socketPath], answering as tailscaled does:
/// it replies as soon as the request headers are complete.
Future<ServerSocket> _serveOnce(
  String socketPath,
  String response, {
  void Function(String request)? onRequest,
}) async {
  final server = await ServerSocket.bind(
    InternetAddress(socketPath, type: InternetAddressType.unix),
    0,
  );
  server.listen((socket) {
    var answered = false;
    socket.listen((data) {
      if (answered) return;
      answered = true;
      onRequest?.call(utf8.decode(data));
      socket.add(utf8.encode(response));
      socket.flush().then((_) => socket.close());
    });
  });
  return server;
}

void main() {
  test('reads the status body over a unix socket, dropping the headers',
      () async {
    final dir = await Directory.systemTemp.createTemp('pistisai-tsdns');
    final socketPath = '${dir.path}/tailscaled.sock';
    const body = '{"Self":{"DNSName":"right-pc.tail5d7400.ts.net."}}';
    var request = '';
    final server = await _serveOnce(
      socketPath,
      'HTTP/1.1 200 OK\r\n'
      'Content-Type: application/json\r\n'
      'Content-Length: ${body.length}\r\n'
      '\r\n$body',
      onRequest: (value) => request = value,
    );

    try {
      final raw = await tailscaleStatusOverUnixSocket(socketPath);

      expect(raw, body);
      expect(jsonDecode(raw!)['Self']['DNSName'], 'right-pc.tail5d7400.ts.net.');
      // The daemon refuses a request that does not name the host it serves.
      expect(request, contains('LocalAPI-Host: local-tailscaled.sock'));
    } finally {
      await server.close();
      await dir.delete(recursive: true);
    }
  });

  test('returns null when the daemon answers with an error status', () async {
    final dir = await Directory.systemTemp.createTemp('pistisai-tsdns');
    final socketPath = '${dir.path}/tailscaled.sock';
    final server = await _serveOnce(
      socketPath,
      'HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n',
    );

    try {
      expect(await tailscaleStatusOverUnixSocket(socketPath), isNull);
    } finally {
      await server.close();
      await dir.delete(recursive: true);
    }
  });

  test('returns null when no socket is listening', () async {
    final dir = await Directory.systemTemp.createTemp('pistisai-tsdns');
    final missing = '${dir.path}/absent.sock';

    try {
      expect(await tailscaleStatusOverUnixSocket(missing), isNull);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}

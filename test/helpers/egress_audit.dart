// Recording-proxy egress audit (issue #1347).
//
// [RecordingProxy] is a proxy on loopback that writes down the host of every
// connection it is asked to open and then refuses it, so nothing reaches the
// network. [EgressAudit] puts it in front of every `dart:io` client of the
// process (package:http, Dio, HttpClient and WebSocket all end up there) and
// compares what the process tried to reach with the egress register
// (`docs/governance/legal/egress-register.json`) for a deployment profile.
//
// How the proxy is wired, and why not with HTTP_PROXY: `dart:io` clients do
// honour the `http_proxy` / `https_proxy` environment variables, but exporting
// them for `flutter test` would also route the Flutter tool's own downloads
// and the build hooks through the proxy. [EgressAudit] therefore installs an
// `HttpOverrides` whose `findProxy` runs inside the app process, for every
// request: loopback and private-network destinations go DIRECT (they are
// allowed and stay on this device), every other destination goes to the
// recording proxy on loopback, which logs `CONNECT host:port` and refuses.
//
// What it does not see: traffic from other processes (the Hermes runtime, a
// llama.cpp server) and native code that bypasses `dart:io`. Those are outside
// the app process and are named as such in the job summary.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/cloud_egress.dart';
import 'package:pistisai/services/egress_guard.dart';

/// A proxy on loopback that records the host of each connection and then
/// refuses it. Raw sockets: a CONNECT line and an absolute-URI request line are
/// both plain text, and `dart:io` uses the first for https and the second for
/// http.
class RecordingProxy {
  RecordingProxy._(this._server, this.port);

  final ServerSocket _server;
  final int port;
  final List<String> hosts = <String>[];

  static Future<RecordingProxy> start() async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final proxy = RecordingProxy._(server, server.port);
    server.listen(proxy._handle);
    return proxy;
  }

  Future<void> _handle(Socket socket) async {
    final buffer = <int>[];
    late StreamSubscription<List<int>> sub;
    sub = socket.listen((chunk) async {
      buffer.addAll(chunk);
      final text = latin1.decode(buffer);
      final lineEnd = text.indexOf('\r\n');
      if (lineEnd < 0) return;
      final requestLine = text.substring(0, lineEnd);
      await sub.cancel();
      final host = _hostOf(requestLine);
      if (host != null) hosts.add(host);
      socket.write(
        'HTTP/1.1 502 Bad Gateway\r\n'
        'Content-Length: 0\r\n'
        'Connection: close\r\n\r\n',
      );
      await socket.flush();
      await socket.close();
    }, onError: (Object _) => socket.destroy());
  }

  static String? _hostOf(String requestLine) {
    final parts = requestLine.split(' ');
    if (parts.length < 2) return null;
    final target = parts[1];
    if (parts[0].toUpperCase() == 'CONNECT') {
      final host = target.split(':').first.trim().toLowerCase();
      return host.isEmpty ? null : host;
    }
    final uri = Uri.tryParse(target);
    final host = uri?.host.toLowerCase() ?? '';
    return host.isEmpty ? null : host;
  }

  /// Waits until [count] connections have been recorded, or [timeout] passes.
  Future<void> waitFor(
    int count, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (hosts.length < count && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  Future<void> stop() => _server.close();
}

/// Hosts the register allows for [profile] ('personal' or 'sealed'): every
/// entry whose `<profile>_allowed` flag is true. Lower case.
Set<String> registerHostsFor(
  String profile, {
  String registerPath = 'docs/governance/legal/egress-register.json',
}) {
  final file = File(registerPath);
  if (!file.existsSync()) {
    throw StateError('the egress register is missing: $registerPath');
  }
  final decoded = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final entries = (decoded['hosts'] as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final flag = '${profile}_allowed';
  return entries
      .where((e) => e[flag] == true)
      .map((e) => (e['host'] as String).toLowerCase())
      .toSet();
}

/// Routes every `dart:io` client of the process through a recording proxy and
/// keeps what it saw. See the library comment.
class EgressAudit {
  EgressAudit._(this.profile, this.proxy, this.allowedHosts);

  /// 'personal' or 'sealed'.
  final String profile;
  final RecordingProxy proxy;

  /// Non-local hosts the register allows for [profile].
  final Set<String> allowedHosts;

  /// Every request URI a `dart:io` client of this process was about to send.
  final List<Uri> requests = <Uri>[];

  /// Every decision the process-wide [EgressGuard] reported (the ledger's input).
  final List<EgressDecision> decisions = <EgressDecision>[];

  HttpOverrides? _previousOverrides;
  EgressGuard? _previousGuard;

  static Future<EgressAudit> start({
    required String profile,
    Set<String>? allowedHosts,
    String registerPath = 'docs/governance/legal/egress-register.json',
  }) async {
    if (profile != 'personal' && profile != 'sealed') {
      throw ArgumentError.value(profile, 'profile', 'personal or sealed');
    }
    final allowed =
        allowedHosts ??
        <String>{
          ...registerHostsFor(profile, registerPath: registerPath),
          // A white-label build carries its own brand hosts, not upstream's.
          if (profile == 'personal') ...EgressGuard.brandHosts(),
        };
    final audit = EgressAudit._(profile, await RecordingProxy.start(), allowed);
    audit._install();
    return audit;
  }

  void _install() {
    _previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _AuditOverrides(this);
    _previousGuard = EgressGuard.instance;
    EgressGuard.instance = EgressGuard(onDecision: decisions.add);
  }

  /// Puts back what [start] replaced and closes the proxy.
  Future<void> stop() async {
    HttpOverrides.global = _previousOverrides;
    final guard = _previousGuard;
    if (guard != null) EgressGuard.instance = guard;
    await proxy.stop();
  }

  bool _isLocal(Uri uri) => CloudEgress.isLocalUri(uri);

  Set<String> get localHosts =>
      requests.where(_isLocal).map((u) => u.host.toLowerCase()).toSet();

  /// Non-local hosts the process tried to reach (seen before the proxy).
  Set<String> get nonLocalHosts => requests
      .where((u) => !_isLocal(u))
      .map((u) => u.host.toLowerCase())
      .toSet();

  /// Guard decisions for hosts that are not local: the ledger rows a run owes.
  List<EgressDecision> get cloudDecisions =>
      decisions.where((d) => d.reason != EgressReason.local).toList();

  /// Everything wrong with the run, one line per finding, host name first.
  List<String> findings() {
    final out = <String>[];
    final seen = <String>{...nonLocalHosts, ...proxy.hosts};
    for (final host in seen.toList()..sort()) {
      if (profile == 'sealed') {
        out.add('$host: left the app in a sealed profile (nothing may)');
      } else if (!allowedHosts.contains(host)) {
        out.add('$host: not in the egress register for $profile');
      }
    }
    final decided = decisions.map((d) => d.host).toSet();
    for (final host in nonLocalHosts.toList()..sort()) {
      if (!decided.contains(host)) {
        out.add(
          '$host: reached without passing the egress guard (no ledger row)',
        );
      }
    }
    for (final d in decisions.where((d) => !d.allowed)) {
      out.add('${d.host}: refused by the egress guard');
    }
    return out;
  }

  /// One line for the job log and summary.
  String report() {
    final nonLocal = nonLocalHosts.toList()..sort();
    final local = localHosts.toList()..sort();
    final result = findings().isEmpty ? 'PASS' : 'FAIL';
    return 'EGRESS AUDIT profile=$profile '
        'local_requests=${requests.where(_isLocal).length} '
        'local_hosts=${local.isEmpty ? '(none)' : local.join(',')} '
        'non_local_requests=${requests.where((u) => !_isLocal(u)).length} '
        'non_local_hosts=${nonLocal.isEmpty ? '(none)' : nonLocal.join(',')} '
        'proxy_connections=${proxy.hosts.length} '
        'ledger_rows_for_cloud_calls=${cloudDecisions.length} '
        'result=$result';
  }

  /// Fails with every offending host name when [findings] is not empty.
  void verify() {
    final problems = findings();
    if (problems.isNotEmpty) {
      throw TestFailure(
        'egress audit failed for profile $profile:\n  ${problems.join('\n  ')}',
      );
    }
  }
}

class _AuditOverrides extends HttpOverrides {
  _AuditOverrides(this._audit);

  final EgressAudit _audit;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (Uri uri) {
      _audit.requests.add(uri);
      return _audit._isLocal(uri)
          ? 'DIRECT'
          : 'PROXY 127.0.0.1:${_audit.proxy.port}';
    };
    return client;
  }
}

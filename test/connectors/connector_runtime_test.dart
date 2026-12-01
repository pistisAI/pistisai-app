import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_models.dart';
import 'package:pistisai/connectors/connector_provider_adapter.dart';
import 'package:pistisai/connectors/connector_runtime.dart';
import 'package:pistisai/connectors/connector_state_machine.dart';
import 'package:pistisai/services/approval_gate_service.dart';

const _readScope = ConnectorScope(
  id: 'mail.read',
  toolId: 'mail.list',
  label: 'Read mail',
);
const _writeScope = ConnectorScope(
  id: 'mail.draft',
  toolId: 'mail.create_draft',
  label: 'Create drafts',
  access: ConnectorAccess.write,
);
const _sendScope = ConnectorScope(
  id: 'mail.send',
  toolId: 'mail.send',
  label: 'Send mail',
  access: ConnectorAccess.send,
);

class _FakeAdapter implements ConnectorProviderAdapter {
  @override
  String get providerId => 'fake-mail';
  @override
  String get displayName => 'Fake mail';
  @override
  bool get readOnly => false;
  @override
  bool get canSend => true;
  @override
  List<ConnectorScope> get offeredScopes =>
      const [_readScope, _writeScope, _sendScope];

  @override
  ConnectorStep beginConnect({
    required ConnectorStateMachine machine,
    ConnectorAccount? existing,
    required String accountId,
    required String operationId,
    required String alias,
    required DateTime now,
    Set<ConnectorScope>? scopes,
  }) {
    return machine.issueLink(
      account: existing,
      providerId: providerId,
      accountId: accountId,
      operationId: operationId,
      alias: alias,
      requestedScopes: [
        for (final s in offeredScopes)
          if (scopes == null || scopes.contains(s)) s,
      ],
      link: Uri(
          scheme: 'pistisai-local', host: 'connector', path: '/$operationId'),
      now: now,
    );
  }

  @override
  ConnectorStep revoke({
    required ConnectorStateMachine machine,
    required ConnectorAccount account,
    required DateTime now,
  }) =>
      machine.revoke(account: account, now: now);
}

class _FakeClient implements ConnectorClient {
  final List<ConnectorRequest> calls = [];
  bool revokeThrows = false;
  bool revokeCalled = false;
  bool executeThrows = false;

  @override
  Uri authorizationLink(String operationId, List<ConnectorScope> scopes) => Uri(
      scheme: 'pistisai-local', host: 'connector', path: '/re/$operationId');

  @override
  Future<bool> revokeRemote(String accountId, String credential) async {
    revokeCalled = true;
    if (revokeThrows) throw StateError('offline');
    return true;
  }

  @override
  Future<ConnectorResult> execute(
    String accountId,
    String credential,
    ConnectorRequest request,
  ) async {
    if (executeThrows) throw StateError('offline');
    calls.add(request);
    return const ConnectorResult.success('ok');
  }
}

class _MemVault implements ConnectorCredentialVault {
  final Map<String, String> data = {};
  @override
  Future<void> delete(String accountId) async => data.remove(accountId);
  @override
  Future<String?> read(String accountId) async => data[accountId];
  @override
  Future<void> write(String accountId, String secret) async =>
      data[accountId] = secret;
}

class _MemStore implements ConnectorAccountStore {
  final Map<String, ConnectorAccount> accounts = {};
  final Map<String, bool> writes = {};
  @override
  Future<ConnectorAccount?> load(String id) async => accounts[id];
  @override
  Future<void> save(ConnectorAccount a) async => accounts[a.id] = a;
  @override
  Future<bool> writesEnabled(String id) async => writes[id] ?? false;
  @override
  Future<void> setWritesEnabled(String id, bool v) async => writes[id] = v;
}

void main() {
  final now = DateTime.utc(2026, 11, 30, 12);
  late _FakeClient client;
  late _MemVault vault;
  late _MemStore store;
  late ApprovalGateService gate;
  late ConnectorService service;

  setUp(() {
    client = _FakeClient();
    vault = _MemVault();
    store = _MemStore();
    gate = ApprovalGateService();
    service = ConnectorService(
      adapter: _FakeAdapter(),
      client: client,
      vault: vault,
      store: store,
      gate: gate,
      clock: () => now,
    );
  });

  tearDown(() => gate.dispose());

  Future<void> connect(Set<ConnectorScope>? scopes,
      {String op = 'op-1'}) async {
    final begun = await service.beginConnect(
      accountId: 'a1',
      operationId: op,
      alias: 'Work',
      scopes: scopes,
    );
    expect(begun.applied, isTrue, reason: begun.errorCode);
    final done = await service.completeConnect(
      accountId: 'a1',
      operation: begun.operation!,
      grantedScopes: begun.operation!.requestedScopes,
      credential: 'secret-token',
    );
    expect(done.account.status, ConnectionStatus.active);
  }

  test('read-only is the default: write and send scopes are refused', () async {
    final step = await service.beginConnect(
      accountId: 'a1',
      operationId: 'op-1',
      alias: 'Work',
      scopes: {_readScope, _sendScope},
    );
    expect(step.applied, isFalse);
    expect(step.errorCode, 'TOOL_NOT_ALLOWED');
    expect(await service.scopesAllowedFor('a1'), [_readScope]);

    await connect(null);
    expect(store.accounts['a1']!.grantedTools.map((t) => t.id), ['mail.list']);
  });

  test('a write scope granted while writes are off fails closed', () async {
    final begun = await service.beginConnect(
      accountId: 'a1',
      operationId: 'op-1',
      alias: 'Work',
    );
    final done = await service.completeConnect(
      accountId: 'a1',
      operation: begun.operation!,
      grantedScopes: const [_readScope, _writeScope],
      credential: 'secret-token',
    );
    expect(done.account.status, ConnectionStatus.failed);
    expect(done.account.grantedTools, isEmpty);
    expect(vault.data, isEmpty);
  });

  test('reads run with the stored credential and record a sync', () async {
    await connect(null);
    final out = await service.read('a1', 'mail.list');
    expect(out.ok, isTrue);
    expect(client.calls.single.access, ConnectorAccess.read);
    expect(store.accounts['a1']!.lastSuccessfulSync, now);
  });

  test('write and send are refused while the account is read-only', () async {
    await connect(null);
    expect((await service.write('a1', 'mail.create_draft')).errorCode,
        'TOOL_NOT_ALLOWED');
    final sent = await service.send('a1', 'mail.send', summary: 'To x');
    expect(sent.errorCode, 'TOOL_NOT_ALLOWED');
    expect(client.calls, isEmpty);
    expect(gate.pendingRequests, isEmpty);
  });

  test('writes need the setting and a granted scope; turning off applies',
      () async {
    await service.setWritesEnabled('a1', true);
    await connect(null);
    expect((await service.write('a1', 'mail.create_draft')).ok, isTrue);
    await service.setWritesEnabled('a1', false);
    final out = await service.write('a1', 'mail.create_draft');
    expect(out.errorCode, 'READ_ONLY');
    expect(client.calls.length, 1);
  });

  test('a read tool cannot be called as a write, and unknown tools fail',
      () async {
    await service.setWritesEnabled('a1', true);
    await connect(null);
    expect(
        (await service.write('a1', 'mail.list')).errorCode, 'TOOL_NOT_ALLOWED');
    expect((await service.read('a1', 'mail.create_draft')).errorCode,
        'TOOL_NOT_ALLOWED');
    expect((await service.read('a1', 'nope')).errorCode, 'TOOL_NOT_ALLOWED');
  });

  test('every send waits for a person and runs only after approval', () async {
    await service.setWritesEnabled('a1', true);
    await connect(null);

    final first = service.send('a1', 'mail.send', summary: 'To a@example.com');
    await Future<void>.delayed(Duration.zero);
    expect(gate.pendingRequests.length, 1);
    final request = gate.pendingRequests.single;
    expect(request.category, CriticalActionCategory.emailSend);
    expect(request.requiresApproval, isTrue);
    expect(client.calls, isEmpty);
    gate.resolve(request.id, ApprovalVerdict.approved);
    expect((await first).ok, isTrue);
    expect(client.calls.single.access, ConnectorAccess.send);

    // A second send asks again: approval is never remembered.
    final second = service.send('a1', 'mail.send', summary: 'To b@example.com');
    await Future<void>.delayed(Duration.zero);
    expect(gate.pendingRequests.length, 1);
    gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
    await second;
    expect(client.calls.length, 2);
  });

  test('a denied or timed-out send never reaches the provider', () async {
    await service.setWritesEnabled('a1', true);
    await connect(null);

    final denied = service.send('a1', 'mail.send', summary: 'To a@example.com');
    await Future<void>.delayed(Duration.zero);
    gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.denied);
    final out = await denied;
    expect(out.ok, isFalse);
    expect(out.denied, isTrue);

    final timed = service.send('a1', 'mail.send', summary: 'To a@example.com');
    await Future<void>.delayed(Duration.zero);
    gate.cancelAllPending();
    expect((await timed).denied, isTrue);
    expect(client.calls, isEmpty);
  });

  test('a send with no summary is refused without asking', () async {
    await service.setWritesEnabled('a1', true);
    await connect(null);
    final out = await service.send('a1', 'mail.send', summary: '  ');
    expect(out.errorCode, 'INVALID_ARGUMENTS');
    expect(gate.pendingRequests, isEmpty);
  });

  test('revoking while an approval is pending blocks the send', () async {
    await service.setWritesEnabled('a1', true);
    await connect(null);
    final pending =
        service.send('a1', 'mail.send', summary: 'To a@example.com');
    await Future<void>.delayed(Duration.zero);
    await service.revoke('a1');
    gate.resolve(gate.pendingRequests.single.id, ApprovalVerdict.approved);
    final out = await pending;
    expect(out.ok, isFalse);
    expect(out.errorCode, 'CONNECTION_REQUIRED');
    expect(client.calls, isEmpty);
  });

  test('revoke closes the account and deletes the token even if offline',
      () async {
    await connect(null);
    client.revokeThrows = true;
    final out = await service.revoke('a1');
    expect(out.ok, isTrue);
    expect(out.remoteRevoked, isFalse);
    expect(client.revokeCalled, isTrue);
    expect(store.accounts['a1']!.status, ConnectionStatus.revoked);
    expect(store.accounts['a1']!.grantedTools, isEmpty);
    expect(vault.data, isEmpty);
    expect((await service.read('a1', 'mail.list')).errorCode,
        'CONNECTION_REQUIRED');
    expect(client.calls, isEmpty);
  });

  test('reconnect re-authorizes and drops tools until completed', () async {
    await connect(null);
    final step = await service.reconnect(accountId: 'a1', operationId: 'op-2');
    expect(step.applied, isTrue);
    expect(step.account.status, ConnectionStatus.pending);
    expect(step.operation!.link.path, '/re/op-2');
    expect((await service.read('a1', 'mail.list')).errorCode,
        'CONNECTION_REQUIRED');

    await service.setWritesEnabled('a1', true);
    final wide = await service.reconnect(
      accountId: 'a1',
      operationId: 'op-3',
      scopes: {_readScope, _writeScope},
    );
    // Still pending from op-2: a second link is not issued over a live one.
    expect(wide.account.status, ConnectionStatus.pending);
  });

  test('a provider error or exception fails closed', () async {
    await connect(null);
    client.executeThrows = true;
    final out = await service.read('a1', 'mail.list');
    expect(out.ok, isFalse);
    expect(out.errorCode, 'PROVIDER_ERROR');
    expect(store.accounts['a1']!.lastSuccessfulSync, isNull);
  });

  test('a missing credential fails closed', () async {
    await connect(null);
    vault.data.clear();
    expect((await service.read('a1', 'mail.list')).errorCode,
        'CONNECTION_REQUIRED');
  });

  test('a failed or expired completion stores no credential', () async {
    final begun = await service.beginConnect(
      accountId: 'a1',
      operationId: 'op-1',
      alias: 'Work',
    );
    final late = ConnectorService(
      adapter: _FakeAdapter(),
      client: client,
      vault: vault,
      store: store,
      gate: gate,
      clock: () => now.add(const Duration(hours: 1)),
    );
    final done = await late.completeConnect(
      accountId: 'a1',
      operation: begun.operation!,
      grantedScopes: const [_readScope],
      credential: 'secret-token',
    );
    expect(done.account.status, ConnectionStatus.expired);
    expect(vault.data, isEmpty);
  });
}

/// Secure-storage implementations of the connector runtime's vault and
/// account store (#1124). Everything is kept in `FlutterSecureStorage` on this
/// device; nothing is synced anywhere.
library;

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'connector_models.dart';
import 'connector_runtime.dart';
import 'imap/imap_account_index.dart';

/// Credentials, one entry per account. The value is the provider's own
/// credential string (for IMAP, host, port, username and password) and is
/// never printed or put in an error.
class SecureConnectorCredentialVault implements ConnectorCredentialVault {
  SecureConnectorCredentialVault({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String prefix = 'connector_credential_';

  final FlutterSecureStorage _storage;

  @override
  Future<void> write(String accountId, String secret) =>
      _storage.write(key: '$prefix$accountId', value: secret);

  @override
  Future<String?> read(String accountId) async {
    try {
      return await _storage.read(key: '$prefix$accountId');
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> delete(String accountId) =>
      _storage.delete(key: '$prefix$accountId');
}

/// Account state and the per-account writes switch, in secure storage too
/// (the alias is usually a mailbox address).
class SecureConnectorAccountStore implements ConnectorAccountStore {
  SecureConnectorAccountStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String accountPrefix = 'connector_account_';
  static const String writesPrefix = 'connector_writes_';

  final FlutterSecureStorage _storage;

  @override
  Future<ConnectorAccount?> load(String accountId) async {
    try {
      final raw = await _storage.read(key: '$accountPrefix$accountId');
      if (raw == null) return null;
      return decodeAccount(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(ConnectorAccount account) => _storage.write(
    key: '$accountPrefix${account.id}',
    value: encodeAccount(account),
  );

  @override
  Future<bool> writesEnabled(String accountId) async {
    try {
      return await _storage.read(key: '$writesPrefix$accountId') == 'true';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> setWritesEnabled(String accountId, bool enabled) => _storage
      .write(key: '$writesPrefix$accountId', value: enabled ? 'true' : 'false');

  static String encodeAccount(ConnectorAccount account) => jsonEncode({
    'id': account.id,
    'providerId': account.providerId,
    'alias': account.alias,
    'status': account.status.name,
    'tools': [
      for (final tool in account.grantedTools)
        {'id': tool.id, 'label': tool.label},
    ],
    'lastSync': account.lastSuccessfulSync?.toUtc().toIso8601String(),
    'pendingOperationId': account.pendingOperationId,
    'pendingExpiresAt': account.pendingLinkExpiresAt?.toUtc().toIso8601String(),
    'errorCode': account.errorCode,
  });

  /// Null for anything that is not a well-formed account record.
  static ConnectorAccount? decodeAccount(String raw) {
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final id = data['id'];
      final providerId = data['providerId'];
      final alias = data['alias'];
      final statusText = data['status'];
      if (id is! String ||
          providerId is! String ||
          alias is! String ||
          statusText is! String) {
        return null;
      }
      final status = parseConnectionStatus(statusText).status;
      if (status == null) return null;
      final tools = <ConnectorTool>[];
      final rawTools = data['tools'];
      if (rawTools is List) {
        for (final item in rawTools) {
          if (item is Map && item['id'] is String && item['label'] is String) {
            tools.add(
              ConnectorTool(
                id: item['id'] as String,
                label: item['label'] as String,
              ),
            );
          }
        }
      }
      DateTime? parseTime(Object? value) =>
          value is String ? DateTime.tryParse(value) : null;
      return ConnectorAccount(
        id: id,
        providerId: providerId,
        alias: alias,
        status: status,
        grantedTools: tools,
        lastSuccessfulSync: parseTime(data['lastSync']),
        pendingOperationId: data['pendingOperationId'] as String?,
        pendingLinkExpiresAt: parseTime(data['pendingExpiresAt']),
        errorCode: data['errorCode'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

/// The list of IMAP account ids, in secure storage next to the accounts.
/// Ids only: no address, host or password.
class SecureImapAccountIndex implements ImapAccountIndex {
  SecureImapAccountIndex({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String key = 'connector_imap_account_ids';

  final FlutterSecureStorage _storage;

  /// Null only when nothing was ever written. A storage or format error is
  /// thrown, so a failed read is never mistaken for "no index yet" and the
  /// stored list is not overwritten.
  @override
  Future<List<String>?> read() async {
    final raw = await _storage.read(key: key);
    if (raw == null) return null;
    final data = jsonDecode(raw);
    if (data is! List) throw const FormatException('IMAP account index');
    return [
      for (final id in data)
        if (id is String && id.isNotEmpty) id,
    ];
  }

  @override
  Future<void> write(List<String> accountIds) =>
      _storage.write(key: key, value: jsonEncode(accountIds));
}

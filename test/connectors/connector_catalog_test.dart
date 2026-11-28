import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/connectors/connector_catalog.dart';
import 'package:pistisai/connectors/connector_models.dart';

void main() {
  const readMail = ConnectorTool(id: 'gmail.list_messages', label: 'Read mail');

  ConnectorSnapshot sample() {
    return const ConnectorSnapshot(
      items: ConnectorSnapshot.doorItems,
      accounts: [
        ConnectorAccount(
          id: 'acct-work',
          providerId: 'google-workspace',
          alias: 'Work mailbox',
          status: ConnectorAccountStatus.connected,
          grantedTools: [readMail],
          lastSuccessfulSync: null,
        ),
        ConnectorAccount(
          id: 'acct-old',
          providerId: 'imap',
          alias: 'Old mailbox',
          status: ConnectorAccountStatus.revoked,
        ),
      ],
    );
  }

  test('the door catalog connects nothing', () {
    expect(ConnectorSnapshot.door.accounts, isEmpty);
    expect(ConnectorSnapshot.door.items, hasLength(3));
    final view = ConnectorCatalogView.query(
      snapshot: ConnectorSnapshot.door,
      search: '',
      category: null,
      chip: ConnectorCatalogChip.all,
    );
    expect(view.connectedCount, 0);
    expect(view.availableCount, 3);
    expect(view.allCount, 3);
    expect(view.connected, isEmpty);
    expect(view.available.map((item) => item.providerId), [
      'google-workspace',
      'microsoft-365',
      'imap',
    ]);
  });

  test('chips count search matches and a revoked account stays available', () {
    final view = ConnectorCatalogView.query(
      snapshot: sample(),
      search: 'mail',
      category: null,
      chip: ConnectorCatalogChip.all,
    );

    expect(view.connected.map((item) => item.providerId), ['google-workspace']);
    expect(view.available.map((item) => item.providerId), [
      'microsoft-365',
      'imap',
    ]);
    expect(view.allCount, 3);
    expect(view.connectedCount, 1);
    expect(view.availableCount, 2);
  });

  test('the connected chip hides available cards without changing counts', () {
    final view = ConnectorCatalogView.query(
      snapshot: sample(),
      search: '',
      category: ConnectorCategory.productivity,
      chip: ConnectorCatalogChip.connected,
    );

    expect(view.connected.map((item) => item.providerId), ['google-workspace']);
    expect(view.available, isEmpty);
    expect(view.allCount, 2);
    expect(view.connectedCount, 1);
    expect(view.availableCount, 1);
  });

  test('search is case-insensitive and an unknown category matches nothing',
      () {
    final view = ConnectorCatalogView.query(
      snapshot: ConnectorSnapshot.door,
      search: '  IMAP  ',
      category: ConnectorCategory.email,
      chip: ConnectorCatalogChip.available,
    );
    expect(view.available.map((item) => item.providerId), ['imap']);
    expect(view.connectedCount, 0);
    expect(view.availableCount, 1);

    final none = ConnectorCatalogView.query(
      snapshot: ConnectorSnapshot.door,
      search: 'not-a-connector',
      category: null,
      chip: ConnectorCatalogChip.all,
    );
    expect(none.allCount, 0);
    expect(none.connected, isEmpty);
    expect(none.available, isEmpty);
  });
}

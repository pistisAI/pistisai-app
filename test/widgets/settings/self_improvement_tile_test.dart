import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/hermes/self_improvement_consent_store.dart';
import 'package:pistisai/services/self_improvement_consent_service.dart';
import 'package:pistisai/widgets/settings/self_improvement_tile.dart';

class _MemoryStore implements SelfImprovementConsentStore {
  _MemoryStore({this.isAvailable = true, this.failWrite = false});

  final bool isAvailable;
  final bool failWrite;
  bool value = false;

  @override
  bool get available => isAvailable;

  @override
  Future<bool> readAllowed() async => value;

  @override
  Future<void> writeAllowed(bool allowed) async {
    if (failWrite) throw StateError('disk full');
    value = allowed;
  }
}

Future<void> _pump(
  WidgetTester tester,
  SelfImprovementConsentService service,
) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SelfImprovementTile(service: service)),
  ));
  await tester.pumpAndSettle();
}

bool _switchOn(WidgetTester tester) => tester
    .widget<Switch>(find.byKey(const Key('self_improvement_switch')))
    .value;

void main() {
  testWidgets('is off by default', (tester) async {
    final store = _MemoryStore();
    await _pump(
      tester,
      SelfImprovementConsentService(
        stateStore: store,
        recordAudit: ({required bool granted}) async {},
      ),
    );
    expect(_switchOn(tester), isFalse);
    expect(store.value, isFalse);
  });

  testWidgets('shows the state the plugin reads, not a remembered value',
      (tester) async {
    final store = _MemoryStore()..value = true;
    await _pump(
      tester,
      SelfImprovementConsentService(
        stateStore: store,
        recordAudit: ({required bool granted}) async {},
      ),
    );
    expect(_switchOn(tester), isTrue);
  });

  testWidgets('turning it on shows the risks and writes nothing on cancel',
      (tester) async {
    final store = _MemoryStore();
    await _pump(
      tester,
      SelfImprovementConsentService(
        stateStore: store,
        recordAudit: ({required bool granted}) async {},
      ),
    );
    await tester.tap(find.byKey(const Key('self_improvement_switch')));
    await tester.pumpAndSettle();
    expect(find.textContaining('create, change and delete its own skills'),
        findsWidgets);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.value, isFalse);
    expect(_switchOn(tester), isFalse);
  });

  testWidgets('confirming turns it on, then off again', (tester) async {
    final store = _MemoryStore();
    final audits = <bool>[];
    await _pump(
      tester,
      SelfImprovementConsentService(
        stateStore: store,
        recordAudit: ({required bool granted}) async => audits.add(granted),
      ),
    );
    await tester.tap(find.byKey(const Key('self_improvement_switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('self_improvement_confirm')));
    await tester.pumpAndSettle();
    expect(store.value, isTrue);
    expect(_switchOn(tester), isTrue);

    await tester.tap(find.byKey(const Key('self_improvement_switch')));
    await tester.pumpAndSettle();
    expect(store.value, isFalse);
    expect(_switchOn(tester), isFalse);
    expect(audits, [true, false]);
  });

  testWidgets('a failed write stays off and says so', (tester) async {
    await _pump(
      tester,
      SelfImprovementConsentService(
        stateStore: _MemoryStore(failWrite: true),
        recordAudit: ({required bool granted}) async {},
      ),
    );
    await tester.tap(find.byKey(const Key('self_improvement_switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('self_improvement_confirm')));
    await tester.pumpAndSettle();
    expect(_switchOn(tester), isFalse);
    expect(find.byKey(const Key('self_improvement_failed')), findsOneWidget);
  });

  testWidgets('a grant that cannot be audited stays off and says so',
      (tester) async {
    final store = _MemoryStore();
    await _pump(
      tester,
      SelfImprovementConsentService(
        stateStore: store,
        recordAudit: ({required bool granted}) async =>
            throw StateError('audit log unavailable'),
      ),
    );
    await tester.tap(find.byKey(const Key('self_improvement_switch')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('self_improvement_confirm')));
    await tester.pumpAndSettle();
    expect(_switchOn(tester), isFalse);
    expect(store.value, isFalse);
    expect(find.textContaining('audit log'), findsOneWidget);
  });

  testWidgets('without a Hermes home it is disabled and labelled',
      (tester) async {
    await _pump(
      tester,
      SelfImprovementConsentService(
        stateStore: _MemoryStore(isAvailable: false),
        recordAudit: ({required bool granted}) async {},
      ),
    );
    expect(find.byKey(const Key('self_improvement_unavailable')),
        findsOneWidget);
    expect(
      tester
          .widget<Switch>(find.byKey(const Key('self_improvement_switch')))
          .onChanged,
      isNull,
    );
  });
}

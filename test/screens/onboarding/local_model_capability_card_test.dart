import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/screens/onboarding/steps/welcome_step.dart';
import 'package:pistisai/screens/onboarding/widgets/local_model_capability_card.dart';
import 'package:pistisai/services/hardware/hardware_capability_service.dart';

const int _gib = LocalModelThresholds.bytesPerGiB;

class _FixedService extends HardwareCapabilityService {
  _FixedService(this._future) : super(useDefaultProbe: false);

  _FixedService.value(LocalModelCapabilityResult result)
      : this(Future.value(result));

  final Future<LocalModelCapabilityResult> _future;

  @override
  Future<HardwareReport> checkReport() async {
    final result = await _future;
    return HardwareReport(
      appRuntime: evaluateAppRuntimeCapability(snapshot: result.snapshot),
      localInference: result,
    );
  }
}

Widget _app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

LocalModelCapabilityResult _loadedOllama() => evaluateLocalModelCapability(
      harness: LocalModelHarnessKind.ollama,
      providers: const [LocalProviderReading('Ollama', loadedModelCount: 1)],
      snapshot: HardwareSnapshot(
        architecture: 'x86_64',
        totalMemoryBytes: 32 * _gib,
      ),
    );

LocalModelCapabilityResult _noHarness({double totalGiB = 64}) =>
    evaluateLocalModelCapability(
      harness: LocalModelHarnessKind.unknown,
      snapshot: HardwareSnapshot(
        architecture: 'x86_64',
        totalMemoryBytes: (totalGiB * _gib).round(),
      ),
    );

LocalModelCapabilityResult _idleProvider() => evaluateLocalModelCapability(
      harness: LocalModelHarnessKind.ollama,
      providers: const [LocalProviderReading('Ollama')],
      snapshot: HardwareSnapshot(
        architecture: 'x86_64',
        totalMemoryBytes: 12 * _gib,
      ),
    );

LocalModelCapabilityResult _hermesSpillOnly() => evaluateLocalModelCapability(
      harness: LocalModelHarnessKind.hermesManaged,
      hermes: const HermesLocalModelEvidence(
        loadedModelIds: [],
        catalog: [HermesCatalogFit(id: 'big', fits: true, spilled: true)],
      ),
    );

void main() {
  testWidgets('shows a checking line until the answer arrives', (tester) async {
    final pending = Completer<LocalModelCapabilityResult>();
    await tester.pumpWidget(
      _app(LocalModelCapabilityCard(service: _FixedService(pending.future))),
    );
    expect(find.byKey(const Key('local_model_capability_checking')),
        findsOneWidget);

    pending.complete(_loadedOllama());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local_model_capability_sufficient')),
        findsOneWidget);
  });

  testWidgets('sufficient names the loaded model that qualified it',
      (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service: _FixedService.value(_loadedOllama()),
    )));
    await tester.pumpAndSettle();
    expect(find.text('This computer can host a local model'), findsOneWidget);
    expect(find.textContaining('Qualified by a loaded model: Ollama'),
        findsOneWidget);
  });

  testWidgets('64 GB of system memory alone is not proven', (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service: _FixedService.value(_noHarness()),
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local_model_capability_sufficient')),
        findsNothing);
    expect(find.byKey(const Key('local_model_capability_unknown')),
        findsOneWidget);
    expect(find.textContaining('no local model harness was detected'),
        findsOneWidget);
  });

  testWidgets('insufficient offers a provided local machine, not the cloud',
      (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service: _FixedService.value(_hermesSpillOnly()),
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local_model_capability_insufficient')),
        findsOneWidget);
    expect(find.textContaining('a local machine we provide'), findsOneWidget);
    expect(find.textContaining('Not proven'), findsOneWidget);
    expect(find.textContaining(RegExp('cloud', caseSensitive: false)),
        findsNothing);
  });

  testWidgets('a running provider with no loaded model is not sufficient',
      (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service: _FixedService.value(_idleProvider()),
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('local_model_capability_sufficient')),
        findsNothing);
    expect(find.textContaining('Ollama is running but reports no loaded model'),
        findsOneWidget);
  });

  testWidgets('unknown states the guideline without claiming support',
      (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service:
          _FixedService.value(LocalModelCapabilityResult.unsupportedPlatform),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Local model check not available'), findsOneWidget);
    expect(find.textContaining('needs harness evidence'), findsOneWidget);
    expect(find.textContaining('not available on this platform'), findsOneWidget);
  });

  testWidgets('insufficient inference never says the app cannot run',
      (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service: _FixedService.value(_hermesSpillOnly()),
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_runtime_capability_unknown')),
        findsOneWidget);
    expect(find.byKey(const Key('local_model_capability_insufficient')),
        findsOneWidget);
  });

  testWidgets('unknown detection is not reported as unsupported',
      (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service:
          _FixedService.value(LocalModelCapabilityResult.unsupportedPlatform),
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('app_runtime_capability_unknown')),
        findsOneWidget);
    expect(find.textContaining('does not mean the app cannot run'),
        findsOneWidget);
  });

  testWidgets('insufficient states which harness signals count', (tester) async {
    await tester.pumpWidget(_app(LocalModelCapabilityCard(
      service: _FixedService.value(_hermesSpillOnly()),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Only harness evidence counts'), findsOneWidget);
    expect(find.textContaining('System memory alone'), findsOneWidget);
  });

  testWidgets('French copy for the insufficient state', (tester) async {
    await tester.pumpWidget(_app(
      LocalModelCapabilityCard(service: _FixedService.value(_hermesSpillOnly())),
      locale: const Locale('fr'),
    ));
    await tester.pumpAndSettle();
    expect(
      find.text(
          "Cet ordinateur n'a peut-être pas le matériel nécessaire pour un modèle local"),
      findsOneWidget,
    );
    expect(find.textContaining('une machine locale que nous fournissons'),
        findsOneWidget);
    expect(find.textContaining('Non prouvé'), findsOneWidget);
  });

  testWidgets('WelcomeStep shows the check when the wizard passes a service',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: SizedBox(
          height: 900,
          width: 1280,
          child: WelcomeStep(
            capabilityService: _FixedService.value(_loadedOllama()),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(LocalModelCapabilityCard), findsOneWidget);
    expect(find.text('This computer can host a local model'), findsOneWidget);
  });

  testWidgets('WelcomeStep without a service shows no hardware claim',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: WelcomeStep()),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(LocalModelCapabilityCard), findsNothing);
  });

  test('download copy names harness evidence and a provided machine', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final text = en.downloadLocalModelRequirement;
    expect(text, contains('harness evidence'));
    expect(text, contains('a local machine we provide'));
    expect(text.toLowerCase(), isNot(contains('no special hardware')));
    final fr = lookupAppLocalizations(const Locale('fr'));
    expect(
      fr.downloadLocalModelRequirement,
      contains('une machine locale que nous fournissons'),
    );
  });
}

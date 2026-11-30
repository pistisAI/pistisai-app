import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hardware/hardware_capability_service.dart';
import 'package:pistisai/services/hardware/hardware_probe.dart';

PlatformHardwareProbe _linuxProbe(int totalKiB, {void Function()? onRun}) {
  return PlatformHardwareProbe(
    operatingSystem: 'linux',
    runCommand: (exe, args, timeout) async {
      onRun?.call();
      if (exe == 'uname') {
        return const ProbeCommandOutput(exitCode: 0, stdout: 'x86_64\n');
      }
      return null; // nvidia-smi not installed
    },
    readFile: (path) async => 'MemTotal: $totalKiB kB\nMemAvailable: 1 kB\n',
  );
}

void main() {
  group('app runtime result is separate from local inference', () {
    test('4 GiB: inference unknown without harness, app runtime still supported',
        () async {
      final service = HardwareCapabilityService(
        probe: _linuxProbe(4 * 1024 * 1024),
        detectHarness: () async => const LocalModelHarnessDetection(
          kind: LocalModelHarnessKind.unknown,
        ),
      );
      final report = await service.checkReport();
      expect(report.localInference.capability, LocalModelCapability.unknown);
      expect(report.localInference.reason,
          LocalModelCapabilityReason.noHarnessDetected);
      expect(report.appRuntime.capability, AppRuntimeCapability.supported);
      expect((await service.checkAppRuntime()).isSupported, isTrue);
    });

    test('loaded Ollama model: both supported', () async {
      final service = HardwareCapabilityService(
        probe: _linuxProbe(32 * 1024 * 1024),
        detectHarness: () async => const LocalModelHarnessDetection(
          kind: LocalModelHarnessKind.ollama,
          providers: [LocalProviderReading('Ollama', loadedModelCount: 1)],
        ),
      );
      final report = await service.checkReport();
      expect(report.localInference.capability, LocalModelCapability.sufficient);
      expect(report.appRuntime.capability, AppRuntimeCapability.supported);
    });

    test('no probe: app runtime unknown, never unsupported', () async {
      final service = HardwareCapabilityService(useDefaultProbe: false);
      final report = await service.checkReport();
      expect(report.appRuntime.capability, AppRuntimeCapability.unknown);
      expect(report.localInference.capability, LocalModelCapability.unknown);
    });

    test('probe returning nothing: app runtime unknown', () {
      expect(
        evaluateAppRuntimeCapability(snapshot: const HardwareSnapshot())
            .capability,
        AppRuntimeCapability.unknown,
      );
    });

    test('inference tiers unchanged by the app runtime rule', () {
      const tiny = HardwareSnapshot(
          architecture: 'x86_64', totalMemoryBytes: 1024 * 1024 * 1024);
      expect(
        evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.unknown,
          snapshot: tiny,
        ).capability,
        LocalModelCapability.unknown,
      );
      expect(evaluateAppRuntimeCapability(snapshot: tiny).isSupported, isTrue);
    });
  });

  test('no probe (web) answers unknown without scanning harness', () async {
    var scanned = false;
    final service = HardwareCapabilityService(
      useDefaultProbe: false,
      detectHarness: () async {
        scanned = true;
        return const LocalModelHarnessDetection(
          kind: LocalModelHarnessKind.ollama,
          providers: [LocalProviderReading('Ollama', loadedModelCount: 1)],
        );
      },
    );
    final r = await service.check();
    expect(r.capability, LocalModelCapability.unknown);
    expect(r.reason, LocalModelCapabilityReason.unsupportedPlatform);
    expect(scanned, isFalse);
  });

  test('harness is detected before any host hardware probe', () async {
    final order = <String>[];
    final service = HardwareCapabilityService(
      probe: PlatformHardwareProbe(
        operatingSystem: 'linux',
        runCommand: (exe, args, timeout) async {
          order.add('probe');
          if (exe == 'uname') {
            return const ProbeCommandOutput(exitCode: 0, stdout: 'x86_64\n');
          }
          return null;
        },
        readFile: (path) async {
          order.add('probe');
          return 'MemTotal: ${32 * 1024 * 1024} kB\n';
        },
      ),
      detectHarness: () async {
        order.add('harness');
        return const LocalModelHarnessDetection(
          kind: LocalModelHarnessKind.ollama,
          providers: [LocalProviderReading('Ollama', loadedModelCount: 1)],
        );
      },
    );
    await service.check();
    expect(order.first, 'harness');
    expect(order.contains('probe'), isTrue);
  });

  test('32 GiB Linux machine with no harness is not sufficient', () async {
    final service = HardwareCapabilityService(
      probe: _linuxProbe(32 * 1024 * 1024),
      detectHarness: () async => const LocalModelHarnessDetection(
        kind: LocalModelHarnessKind.unknown,
      ),
    );
    final r = await service.check();
    expect(r.capability, isNot(LocalModelCapability.sufficient));
    expect(r.reason, LocalModelCapabilityReason.noHarnessDetected);
    expect(r.snapshot?.architecture, 'x86_64');
  });

  test('Hermes loaded model qualifies without host VRAM gate', () async {
    final service = HardwareCapabilityService(
      probe: _linuxProbe(4 * 1024 * 1024),
      detectHarness: () async => const LocalModelHarnessDetection(
        kind: LocalModelHarnessKind.hermesManaged,
        hermes: HermesLocalModelEvidence(
          loadedModelIds: ['qwen'],
          catalog: [],
        ),
      ),
    );
    final r = await service.check();
    expect(r.capability, LocalModelCapability.sufficient);
    expect(r.reason, LocalModelCapabilityReason.hermesLoadedModel);
  });

  test('answers insufficient, then sufficient once Ollama has a model',
      () async {
    var providers = <LocalProviderReading>[
      const LocalProviderReading('Ollama'),
    ];
    final service = HardwareCapabilityService(
      probe: _linuxProbe(12 * 1024 * 1024),
      detectHarness: () async => LocalModelHarnessDetection(
        kind: LocalModelHarnessKind.ollama,
        providers: providers,
      ),
    );
    expect(
        (await service.check()).capability, LocalModelCapability.insufficient);

    providers = [const LocalProviderReading('Ollama', loadedModelCount: 1)];
    // Cached until refresh.
    expect(
        (await service.check()).capability, LocalModelCapability.insufficient);
    final r = await service.refresh();
    expect(r.capability, LocalModelCapability.sufficient);
    expect(r.localProviderNames, ['Ollama']);
    expect(r.loadedModelProviderNames, ['Ollama']);
    expect(r.reason, LocalModelCapabilityReason.loadedModel);
    expect(service.lastResult, same(r));
  });

  test('the result is computed once and shared', () async {
    var harnessRuns = 0;
    final service = HardwareCapabilityService(
      probe: _linuxProbe(32 * 1024 * 1024),
      detectHarness: () async {
        harnessRuns++;
        return const LocalModelHarnessDetection(
          kind: LocalModelHarnessKind.unknown,
        );
      },
    );
    final a = await service.check();
    final runsAfterFirst = harnessRuns;
    final b = await service.check();
    expect(identical(a, b), isTrue);
    expect(harnessRuns, runsAfterFirst);
  });

  test('a failing harness detect does not fail the check', () async {
    final service = HardwareCapabilityService(
      probe: _linuxProbe(4 * 1024 * 1024),
      detectHarness: () async => throw StateError('boom'),
    );
    final r = await service.check();
    expect(r.capability, LocalModelCapability.unknown);
    expect(r.reason, LocalModelCapabilityReason.noHarnessDetected);
  });

  test('a probe that throws everywhere still answers from harness', () async {
    final service = HardwareCapabilityService(
      probe: PlatformHardwareProbe(
        operatingSystem: 'linux',
        runCommand: (_, __, ___) async => throw StateError('no process'),
        readFile: (_) async => throw StateError('no file'),
      ),
      detectHarness: () async => const LocalModelHarnessDetection(
        kind: LocalModelHarnessKind.hermesManaged,
        hermes: HermesLocalModelEvidence(
          loadedModelIds: [],
          catalog: [
            HermesCatalogFit(id: 'm', fits: true, spilled: false),
          ],
        ),
      ),
    );
    final r = await service.check();
    expect(r.capability, LocalModelCapability.sufficient);
    expect(r.reason, LocalModelCapabilityReason.hermesCatalogGpuFit);
  });
}

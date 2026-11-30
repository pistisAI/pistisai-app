import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hardware/local_model_capability.dart';

const int _gib = LocalModelThresholds.bytesPerGiB;

HardwareSnapshot _snap({
  String? arch = 'x86_64',
  double? totalGiB,
  double? gpuFreeGiB,
  String? gpuName,
  bool unified = false,
}) =>
    HardwareSnapshot(
      architecture: arch,
      totalMemoryBytes: totalGiB == null ? null : (totalGiB * _gib).round(),
      gpuName: gpuName ?? (gpuFreeGiB != null || unified ? 'GPU' : null),
      gpuFreeMemoryBytes:
          gpuFreeGiB == null ? null : (gpuFreeGiB * _gib).round(),
      gpuSharesSystemMemory: unified,
    );

const _loadedOllama = [LocalProviderReading('Ollama', loadedModelCount: 2)];
const _idleLmStudio = [LocalProviderReading('LM Studio')];

void main() {
  group('evaluateLocalModelCapability (harness-first, #1220 Q35)', () {
    test('unknown harness -> unknown, never sufficient from RAM', () {
      final r = evaluateLocalModelCapability(
        harness: LocalModelHarnessKind.unknown,
        snapshot: _snap(totalGiB: 64),
      );
      expect(r.capability, LocalModelCapability.unknown);
      expect(r.reason, LocalModelCapabilityReason.noHarnessDetected);
      expect(r.harness, LocalModelHarnessKind.unknown);
    });

    test('64 GiB RAM, no harness -> NOT sufficient (system RAM never qualifies)',
        () {
      final r = evaluateLocalModelCapability(
        harness: LocalModelHarnessKind.unknown,
        snapshot: _snap(totalGiB: 64),
      );
      expect(r.capability, isNot(LocalModelCapability.sufficient));
    });

    test('8 GiB free VRAM alone is not a standalone sufficient signal', () {
      final r = evaluateLocalModelCapability(
        harness: LocalModelHarnessKind.unknown,
        snapshot: _snap(totalGiB: 32, gpuFreeGiB: 10),
      );
      expect(r.capability, isNot(LocalModelCapability.sufficient));
      expect(r.reason, LocalModelCapabilityReason.noHarnessDetected);
    });

    test('Apple unified memory alone is not a standalone sufficient signal',
        () {
      final r = evaluateLocalModelCapability(
        harness: LocalModelHarnessKind.unknown,
        snapshot: _snap(arch: 'arm64', totalGiB: 16, unified: true),
      );
      expect(r.capability, isNot(LocalModelCapability.sufficient));
    });

    group('Hermes managed', () {
      test('loaded models on /status -> sufficient', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.hermesManaged,
          hermes: const HermesLocalModelEvidence(
            loadedModelIds: ['qwen-7b'],
            catalog: [],
          ),
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.reason, LocalModelCapabilityReason.hermesLoadedModel);
        expect(r.loadedModelProviderNames, ['Hermes']);
      });

      test('catalog GPU fit without spill -> sufficient, no app VRAM number',
          () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.hermesManaged,
          hermes: const HermesLocalModelEvidence(
            loadedModelIds: [],
            catalog: [
              HermesCatalogFit(id: 'small', fits: true, spilled: false),
            ],
          ),
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.reason, LocalModelCapabilityReason.hermesCatalogGpuFit);
      });

      test('catalog only spilled fits -> insufficient (system RAM spill)', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.hermesManaged,
          hermes: const HermesLocalModelEvidence(
            loadedModelIds: [],
            catalog: [
              HermesCatalogFit(id: 'big', fits: true, spilled: true),
            ],
          ),
        );
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.hermesCatalogSpillOnly);
      });

      test('catalog with no fits -> insufficient', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.hermesManaged,
          hermes: const HermesLocalModelEvidence(
            loadedModelIds: [],
            catalog: [
              HermesCatalogFit(id: 'huge', fits: false),
            ],
          ),
        );
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.hermesCatalogNoFit);
      });

      test('Hermes present but no status/catalog evidence -> unknown', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.hermesManaged,
          hermes: null,
          snapshot: _snap(totalGiB: 64, gpuFreeGiB: 12),
        );
        expect(r.capability, LocalModelCapability.unknown);
        expect(
          r.reason,
          LocalModelCapabilityReason.harnessEvidenceUnavailable,
        );
      });

      test('does not inherit host free-VRAM as proof when catalog is empty', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.hermesManaged,
          hermes: const HermesLocalModelEvidence(
            loadedModelIds: [],
            catalog: [],
          ),
          snapshot: _snap(totalGiB: 64, gpuFreeGiB: 12),
        );
        expect(r.capability, LocalModelCapability.unknown);
        expect(
          r.reason,
          LocalModelCapabilityReason.harnessEvidenceUnavailable,
        );
      });
    });

    group('external providers (do not inherit Hermes)', () {
      test('Ollama with a loaded model -> sufficient', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.ollama,
          providers: _loadedOllama,
          // Hermes-style catalog must be ignored for external harnesses.
          hermes: const HermesLocalModelEvidence(
            loadedModelIds: ['ignored'],
            catalog: [
              HermesCatalogFit(id: 'x', fits: true, spilled: false),
            ],
          ),
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.reason, LocalModelCapabilityReason.loadedModel);
        expect(r.loadedModelProviderNames, ['Ollama']);
      });

      test('LM Studio reachable with zero loaded models -> NOT sufficient', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.lmStudio,
          providers: _idleLmStudio,
          snapshot: _snap(totalGiB: 64),
        );
        expect(r.capability, isNot(LocalModelCapability.sufficient));
        expect(r.reason, LocalModelCapabilityReason.providerWithoutLoadedModel);
      });

      test('llama.cpp with a loaded model -> sufficient', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.llamaCpp,
          providers: const [
            LocalProviderReading('llama.cpp', loadedModelCount: 1),
          ],
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.reason, LocalModelCapabilityReason.loadedModel);
      });

      test('external with no loaded model ignores host VRAM threshold', () {
        final r = evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.ollama,
          providers: _idleLmStudio,
          snapshot: _snap(totalGiB: 64, gpuFreeGiB: 16),
        );
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.providerWithoutLoadedModel);
      });
    });

    test('unsupported platform helper stays unknown', () {
      expect(
        LocalModelCapabilityResult.unsupportedPlatform.capability,
        LocalModelCapability.unknown,
      );
      expect(
        LocalModelCapabilityResult.unsupportedPlatform.reason,
        LocalModelCapabilityReason.unsupportedPlatform,
      );
    });
  });

  test('the app-runtime result ignores the local-inference rule (#1127)', () {
    final snap = _snap(totalGiB: 64);
    expect(
      evaluateLocalModelCapability(
        harness: LocalModelHarnessKind.unknown,
        snapshot: snap,
      ).capability,
      LocalModelCapability.unknown,
    );
    expect(evaluateAppRuntimeCapability(snapshot: snap).isSupported, isTrue);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hardware/local_model_capability.dart';

const int _gib = LocalModelThresholds.bytesPerGiB;

HardwareSnapshot _snap({
  String? arch = 'x86_64',
  double? totalGiB,
  double? gpuGiB,
  double? gpuFreeGiB,
  String? gpuName,
  bool unified = false,
}) =>
    HardwareSnapshot(
      architecture: arch,
      totalMemoryBytes: totalGiB == null ? null : (totalGiB * _gib).round(),
      gpuName: gpuName ?? (gpuGiB != null || unified ? 'GPU' : null),
      gpuMemoryBytes: gpuGiB == null ? null : (gpuGiB * _gib).round(),
      gpuFreeMemoryBytes:
          gpuFreeGiB == null ? null : (gpuFreeGiB * _gib).round(),
      gpuSharesSystemMemory: unified,
    );

const _loadedOllama = [LocalProviderReading('Ollama', loadedModelCount: 2)];
const _idleLmStudio = [LocalProviderReading('LM Studio')];

void main() {
  group('evaluateLocalModelCapability', () {
    test('no probe for this platform -> unknown', () {
      final r = evaluateLocalModelCapability(snapshot: null);
      expect(r.capability, LocalModelCapability.unknown);
      expect(r.reason, LocalModelCapabilityReason.unsupportedPlatform);
    });

    test('nothing readable and no provider -> unknown', () {
      final r = evaluateLocalModelCapability(snapshot: _snap());
      expect(r.capability, LocalModelCapability.unknown);
      expect(r.reason, LocalModelCapabilityReason.probeFailed);
    });

    group('system RAM alone never qualifies (#1220)', () {
      test('64 GiB RAM, no GPU, no provider -> NOT sufficient', () {
        final r = evaluateLocalModelCapability(snapshot: _snap(totalGiB: 64));
        expect(r.capability, isNot(LocalModelCapability.sufficient));
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.noGpuOrLoadedModel);
      });

      test('a "16 GB" machine reporting 15.5 GiB, no GPU -> NOT sufficient',
          () {
        final r = evaluateLocalModelCapability(snapshot: _snap(totalGiB: 15.5));
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.noGpuOrLoadedModel);
      });

      test('unknown architecture is not held against, but RAM still fails', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(arch: null, totalGiB: 32),
        );
        expect(r.capability, LocalModelCapability.insufficient);
      });

      test('total GPU memory (not free) does not qualify', () {
        // 12 GiB card with 1.9 GiB free, as seen on a real machine.
        final r = evaluateLocalModelCapability(
          snapshot: _snap(totalGiB: 62, gpuGiB: 12, gpuFreeGiB: 1.9),
        );
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.gpuFreeMemoryTooLow);
      });
    });

    group('loaded-model path', () {
      test('provider with a loaded model -> sufficient, even if RAM unread',
          () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(),
          providers: _loadedOllama,
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.reason, LocalModelCapabilityReason.loadedModel);
        expect(r.loadedModelProviderNames, ['Ollama']);
        expect(r.localProviderReachable, isTrue);
      });

      test('provider reachable with zero loaded models -> NOT sufficient', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(totalGiB: 64),
          providers: _idleLmStudio,
        );
        expect(r.capability, isNot(LocalModelCapability.sufficient));
        expect(r.reason, LocalModelCapabilityReason.providerWithoutLoadedModel);
        expect(r.localProviderReachable, isTrue);
        expect(r.loadedModelProviderNames, isEmpty);
      });

      test('a mix: only the provider with a model counts', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(totalGiB: 8),
          providers: const [
            LocalProviderReading('LM Studio'),
            LocalProviderReading('Ollama', loadedModelCount: 1),
          ],
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.localProviderNames, ['LM Studio', 'Ollama']);
        expect(r.loadedModelProviderNames, ['Ollama']);
      });
    });

    group('available-VRAM path', () {
      test('enough FREE video memory -> sufficient', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(totalGiB: 32, gpuGiB: 12, gpuFreeGiB: 10),
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.reason, LocalModelCapabilityReason.dedicatedGpuFreeMemory);
      });

      test('exactly the reused threshold of free memory -> sufficient', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(
            totalGiB: 32,
            gpuFreeGiB: LocalModelThresholds.minimumGpuMemoryGiB.toDouble(),
          ),
        );
        expect(r.capability, LocalModelCapability.sufficient);
      });

      test('free memory below the threshold -> insufficient', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(totalGiB: 32, gpuGiB: 12, gpuFreeGiB: 4),
        );
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.gpuFreeMemoryTooLow);
      });

      test('GPU whose free memory cannot be read is not proof, and says so',
          () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(totalGiB: 64, gpuGiB: 16, gpuName: 'AMD GPU'),
        );
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.gpuFreeMemoryUnknown);
      });
    });

    group('Apple unified-memory path', () {
      test('Apple Silicon with enough unified memory -> labelled unified', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(arch: 'arm64', totalGiB: 16, unified: true),
        );
        expect(r.capability, LocalModelCapability.sufficient);
        expect(r.reason, LocalModelCapabilityReason.appleUnifiedMemory);
      });

      test('unified memory below the reused threshold -> not proven', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(arch: 'arm64', totalGiB: 4, unified: true),
        );
        expect(r.capability, LocalModelCapability.insufficient);
      });

      test('arm64 without a shared-memory GPU gets no unified credit', () {
        final r = evaluateLocalModelCapability(
          snapshot: _snap(arch: 'arm64', totalGiB: 32),
        );
        expect(r.capability, LocalModelCapability.insufficient);
        expect(r.reason, LocalModelCapabilityReason.noGpuOrLoadedModel);
      });
    });

    test('32-bit architecture -> insufficient even with a loaded model', () {
      final r = evaluateLocalModelCapability(
        snapshot: _snap(arch: 'armv7l', totalGiB: 32),
        providers: _loadedOllama,
      );
      expect(r.capability, LocalModelCapability.insufficient);
      expect(r.reason, LocalModelCapabilityReason.unsupportedArchitecture);
    });
  });

  test('the app-runtime result ignores the local-inference rule (#1127)', () {
    final snap = _snap(totalGiB: 64);
    expect(
      evaluateLocalModelCapability(snapshot: snap).capability,
      LocalModelCapability.insufficient,
    );
    expect(evaluateAppRuntimeCapability(snapshot: snap).isSupported, isTrue);
  });
}

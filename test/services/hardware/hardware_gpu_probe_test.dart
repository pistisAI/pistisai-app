import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/services/hardware/hardware_parsers.dart';
import 'package:pistisai/services/hardware/hardware_probe.dart';
import 'package:pistisai/services/hardware/local_model_capability.dart';

const int _gib = 1024 * 1024 * 1024;
const int _sixteenGb = 17163091968;

const String _meminfo = 'MemTotal: 32594332 kB\nMemAvailable: 20123456 kB\n';
const String _vmStat = '''
Mach Virtual Memory Statistics: (page size of 16384 bytes)
Pages free:                               10000.
Pages inactive:                           50000.
''';
const String _rocmJson = '{"card0": {"VRAM Total Memory (B)": "17163091968", '
    '"VRAM Total Used Memory (B)": "123"}}';

class _FakeMachine {
  _FakeMachine(this.outputs, {this.files = const {}});

  final Map<String, ProbeCommandOutput?> outputs;
  final Map<String, String> files;
  final List<List<String>> calls = [];

  Future<ProbeCommandOutput?> run(
    String executable,
    List<String> arguments,
    Duration timeout,
  ) async {
    calls.add([executable, ...arguments]);
    if (!outputs.containsKey(executable)) {
      throw StateError('not installed: $executable');
    }
    return outputs[executable];
  }

  Future<String?> read(String path) async => files[path];
}

ProbeCommandOutput _ok(String stdout) =>
    ProbeCommandOutput(exitCode: 0, stdout: stdout);

PlatformHardwareProbe _probe(String os, _FakeMachine m) =>
    PlatformHardwareProbe(
      operatingSystem: os,
      runCommand: m.run,
      readFile: m.read,
      environment: const {'PROCESSOR_ARCHITECTURE': 'AMD64'},
    );

void main() {
  group('parsers', () {
    test('rocm-smi JSON', () {
      expect(parseRocmSmiVram(_rocmJson).memoryBytes, _sixteenGb);
      expect(parseRocmSmiVram('not json').memoryBytes, isNull);
      expect(parseRocmSmiVram('{"card0": {"x": "1"}}').memoryBytes, isNull);
    });

    test('sysfs only counts AMD vendor cards', () {
      expect(
        parseAmdSysfsVramTotal(vendor: '0x1002\n', vramTotal: '8589934592\n'),
        8 * _gib,
      );
      expect(
        parseAmdSysfsVramTotal(vendor: '0x10de', vramTotal: '8589934592'),
        isNull,
      );
      expect(parseAmdSysfsVramTotal(vendor: '0x1002', vramTotal: 'x'), isNull);
    });

    test('Windows adapters: AMD only, real size or unknown', () {
      final w = parseWindowsAmdAdapters(
        'Intel(R) UHD Graphics|\r\nAMD Radeon RX 7800 XT|17163091968\r\n',
      );
      expect(w.name, 'AMD Radeon RX 7800 XT');
      expect(w.memoryBytes, _sixteenGb);
      final unknown = parseWindowsAmdAdapters('AMD Radeon(TM) Graphics|\r\n');
      expect(unknown.name, 'AMD Radeon(TM) Graphics');
      expect(unknown.memoryBytes, isNull);
      expect(
        parseWindowsAmdAdapters('Intel(R) UHD Graphics|1\r\n').name,
        isNull,
      );
    });
  });

  group('AMD on Linux', () {
    test('rocm-smi', () async {
      final m = _FakeMachine(
        {'uname': _ok('x86_64\n'), 'rocm-smi': _ok(_rocmJson)},
        files: {'/proc/meminfo': _meminfo},
      );
      final s = (await _probe('linux', m).read())!;
      expect(s.gpuName, 'AMD GPU');
      expect(s.gpuMemoryBytes, _sixteenGb);
      expect(
        m.calls,
        anyElement(equals(['rocm-smi', '--showmeminfo', 'vram', '--json'])),
      );
    });

    test('sysfs when rocm-smi is missing, skipping non-AMD cards', () async {
      final m = _FakeMachine(
        {'uname': _ok('x86_64\n')},
        files: {
          '/proc/meminfo': _meminfo,
          '/sys/class/drm/card0/device/vendor': '0x8086\n',
          '/sys/class/drm/card0/device/mem_info_vram_total': '999\n',
          '/sys/class/drm/card1/device/vendor': '0x1002\n',
          '/sys/class/drm/card1/device/mem_info_vram_total': '8589934592\n',
        },
      );
      final s = (await _probe('linux', m).read())!;
      expect(s.gpuName, 'AMD GPU');
      expect(s.gpuMemoryBytes, 8 * _gib);
    });

    test('no tool and no sysfs file means no GPU, not a crash', () async {
      final m = _FakeMachine(
        {'uname': _ok('x86_64\n')},
        files: {'/proc/meminfo': _meminfo},
      );
      final s = (await _probe('linux', m).read())!;
      expect(s.gpuName, isNull);
      expect(s.gpuMemoryBytes, isNull);
      expect(s.totalMemoryBytes, isNotNull);
    });

    test('keeps the GPU with more memory when NVIDIA and AMD are present',
        () async {
      final m = _FakeMachine(
        {
          'uname': _ok('x86_64\n'),
          'nvidia-smi': _ok('NVIDIA GeForce GTX 1650, 4096\n'),
          'rocm-smi': _ok(_rocmJson),
        },
        files: {'/proc/meminfo': _meminfo},
      );
      final s = (await _probe('linux', m).read())!;
      expect(s.gpuName, 'AMD GPU');
      expect(s.gpuMemoryBytes, _sixteenGb);
    });

    test('a hanging rocm-smi times out and sysfs is still read', () async {
      final never = Completer<ProbeCommandOutput?>();
      final probe = PlatformHardwareProbe(
        operatingSystem: 'linux',
        runCommand: (exe, _, __) =>
            exe == 'rocm-smi' ? never.future : Future.value(_ok('x86_64\n')),
        readFile: (path) async => switch (path) {
          '/sys/class/drm/card0/device/vendor' => '0x1002',
          '/sys/class/drm/card0/device/mem_info_vram_total' => '4294967296',
          _ => null,
        },
        probeTimeout: const Duration(milliseconds: 20),
      );
      final s = (await probe.read())!;
      expect(s.gpuMemoryBytes, 4 * _gib);
    });
  });

  group('AMD on Windows', () {
    test('reads real VRAM from the registry script, not AdapterRAM', () async {
      final m = _FakeMachine({
        'powershell': _ok('AMD Radeon RX 7800 XT|17163091968\r\n'),
      });
      final s = (await _probe('windows', m).read())!;
      expect(s.gpuName, 'AMD Radeon RX 7800 XT');
      expect(s.gpuMemoryBytes, _sixteenGb);
      expect(
        m.calls.any(
          (c) =>
              c.first == 'powershell' &&
              c.last == PlatformHardwareProbe.windowsGpuScript,
        ),
        isTrue,
      );
      expect(
        PlatformHardwareProbe.windowsGpuScript,
        isNot(contains('AdapterRAM')),
      );
    });

    test('no published size gives a named GPU with unknown memory', () async {
      final m = _FakeMachine({
        'powershell': _ok('AMD Radeon(TM) Graphics|\r\n'),
      });
      final s = (await _probe('windows', m).read())!;
      expect(s.gpuName, 'AMD Radeon(TM) Graphics');
      expect(s.gpuMemoryBytes, isNull);
    });

    test('PowerShell missing means no GPU', () async {
      final m = _FakeMachine({'powershell': null});
      final s = (await _probe('windows', m).read())!;
      expect(s.gpuName, isNull);
    });
  });

  group('Apple Silicon', () {
    test('GPU present on shared memory, labelled as unified memory', () async {
      final m = _FakeMachine({
        'sysctl': _ok('17179869184\n'),
        'uname': _ok('arm64\n'),
        'vm_stat': _ok(_vmStat),
      });
      final s = (await _probe('macos', m).read())!;
      expect(s.gpuName, isNotNull);
      expect(s.gpuSharesSystemMemory, isTrue);
      expect(s.gpuMemoryBytes, isNull);
      // Unified memory alone is never a sufficient local-model signal (#1220).
      expect(
        evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.unknown,
          snapshot: s,
        ).capability,
        isNot(LocalModelCapability.sufficient),
      );
    });

    test('a small unified-memory machine is not proven by RAM alone', () {
      const s = HardwareSnapshot(
        architecture: 'arm64',
        totalMemoryBytes: 4 * _gib,
        gpuName: 'Apple M1',
        gpuSharesSystemMemory: true,
      );
      expect(
        evaluateLocalModelCapability(
          harness: LocalModelHarnessKind.unknown,
          snapshot: s,
        ).reason,
        LocalModelCapabilityReason.noHarnessDetected,
      );
    });

    test('Intel Mac reports no GPU', () async {
      final m = _FakeMachine({
        'sysctl': _ok('17179869184\n'),
        'uname': _ok('x86_64\n'),
        'vm_stat': _ok(_vmStat),
      });
      final s = (await _probe('macos', m).read())!;
      expect(s.gpuName, isNull);
      expect(s.gpuSharesSystemMemory, isFalse);
    });
  });
}

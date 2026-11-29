import 'hardware_parsers.dart';
import 'local_model_capability.dart';

/// Output of one command the probe ran.
class ProbeCommandOutput {
  const ProbeCommandOutput({required this.exitCode, required this.stdout});

  final int exitCode;
  final String stdout;
}

/// Runs [executable] with [arguments] (an argument list, never a shell
/// string) and returns its output, or null when it is missing, fails to
/// start, or does not finish within [timeout].
typedef ProbeCommandRunner = Future<ProbeCommandOutput?> Function(
  String executable,
  List<String> arguments,
  Duration timeout,
);

/// Reads a local text file, or returns null when it cannot be read.
typedef ProbeFileReader = Future<String?> Function(String path);

/// Reads hardware signals from this computer (#1077).
///
/// Everything platform-specific is injected, so tests feed recorded outputs
/// and never touch the real machine. Each probe is time-bound and any error
/// leaves its field null; [read] never throws. Nothing is installed and no
/// network call is made.
class PlatformHardwareProbe {
  PlatformHardwareProbe({
    required this.operatingSystem,
    required ProbeCommandRunner runCommand,
    required ProbeFileReader readFile,
    Map<String, String> environment = const {},
    this.probeTimeout = defaultProbeTimeout,
  })  : _run = runCommand,
        _readFile = readFile,
        _environment = environment;

  static const Duration defaultProbeTimeout = Duration(seconds: 3);

  /// Fixed PowerShell script: total bytes on line 1, free KiB on line 2.
  static const String windowsMemoryScript =
      '(Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory; '
      '(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory';

  static const List<String> nvidiaSmiArguments = [
    '--query-gpu=name,memory.total,memory.free',
    '--format=csv,noheader,nounits',
  ];

  /// Fixed PowerShell script: one `DriverDesc|bytes` line per display adapter.
  /// Reads the 64-bit `HardwareInformation.qwMemorySize` registry value, not
  /// `Win32_VideoController.AdapterRAM` (a 32-bit field that is wrong above
  /// 4 GB).
  static const String windowsGpuScript =
      r"Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\"
      r"{4d36e968-e325-11ce-bfc1-08002be10318}\0*' -ErrorAction "
      r"SilentlyContinue | ForEach-Object { $_.DriverDesc + '|' + "
      r"$_.'HardwareInformation.qwMemorySize' }";

  static const List<String> rocmSmiArguments = [
    '--showmeminfo',
    'vram',
    '--json',
  ];

  /// Card indices read under `/sys/class/drm` (`card0` .. `card7`).
  static const int sysfsCardCount = 8;

  /// As reported by `Platform.operatingSystem` (`linux`, `macos`, `windows`).
  final String operatingSystem;
  final Duration probeTimeout;
  final ProbeCommandRunner _run;
  final ProbeFileReader _readFile;
  final Map<String, String> _environment;

  /// True when this probe knows how to read [operatingSystem].
  bool get isSupported =>
      const {'linux', 'macos', 'windows'}.contains(operatingSystem);

  /// Reads the snapshot, or returns null when the platform is not supported.
  Future<HardwareSnapshot?> read() async {
    switch (operatingSystem) {
      case 'linux':
        return _readLinux();
      case 'macos':
        return _readMac();
      case 'windows':
        return _readWindows();
      default:
        return null;
    }
  }

  Future<String?> _stdout(String executable, List<String> arguments) async {
    try {
      final output =
          await _run(executable, arguments, probeTimeout).timeout(probeTimeout);
      if (output == null || output.exitCode != 0) return null;
      return output.stdout;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _file(String path) async {
    try {
      return await _readFile(path).timeout(probeTimeout);
    } catch (_) {
      return null;
    }
  }

  Future<({String? name, int? memoryBytes, int? freeBytes})> _nvidia() async {
    final out = await _stdout('nvidia-smi', nvidiaSmiArguments);
    if (out == null) return (name: null, memoryBytes: null, freeBytes: null);
    return parseNvidiaSmi(out);
  }

  /// AMD readings carry total memory only: free memory is not read for them,
  /// so they are labelled and not counted as proof.
  ({String? name, int? memoryBytes, int? freeBytes}) _withoutFree(
    ({String? name, int? memoryBytes}) gpu,
  ) =>
      (name: gpu.name, memoryBytes: gpu.memoryBytes, freeBytes: null);

  /// AMD on Linux: `rocm-smi` when installed, else the amdgpu sysfs files.
  Future<({String? name, int? memoryBytes})> _amdLinux() async {
    final out = await _stdout('rocm-smi', rocmSmiArguments);
    if (out != null) {
      final parsed = parseRocmSmiVram(out);
      if (parsed.memoryBytes != null) return parsed;
    }
    final sizes = await Future.wait<int?>([
      for (var i = 0; i < sysfsCardCount; i++)
        _sysfsVram('/sys/class/drm/card$i/device'),
    ]);
    int? best;
    for (final bytes in sizes) {
      if (bytes != null && (best == null || bytes > best)) best = bytes;
    }
    return (name: best == null ? null : 'AMD GPU', memoryBytes: best);
  }

  Future<int?> _sysfsVram(String deviceDir) async {
    final vendor = await _file('$deviceDir/vendor');
    if (vendor == null) return null;
    return parseAmdSysfsVramTotal(
      vendor: vendor,
      vramTotal: await _file('$deviceDir/mem_info_vram_total'),
    );
  }

  Future<({String? name, int? memoryBytes})> _amdWindows() async {
    final out = await _stdout('powershell', const [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      windowsGpuScript,
    ]);
    if (out == null) return (name: null, memoryBytes: null);
    return parseWindowsAmdAdapters(out);
  }

  /// The detected GPU with the most memory; a named GPU with unknown memory
  /// is kept only when none reports memory.
  ({String? name, int? memoryBytes, int? freeBytes}) _bestGpu(
    List<({String? name, int? memoryBytes, int? freeBytes})> candidates,
  ) {
    ({String? name, int? memoryBytes, int? freeBytes})? best;
    int? free;
    for (final c in candidates) {
      final f = c.freeBytes;
      if (f != null && (free == null || f > free)) free = f;
      if (c.name == null) continue;
      final current = best;
      if (current == null ||
          (c.memoryBytes ?? -1) > (current.memoryBytes ?? -1)) {
        best = c;
      }
    }
    return best == null
        ? (name: null, memoryBytes: null, freeBytes: null)
        : (name: best.name, memoryBytes: best.memoryBytes, freeBytes: free);
  }

  Future<HardwareSnapshot> _readLinux() async {
    final results = await Future.wait<Object?>([
      _file('/proc/meminfo'),
      _stdout('uname', const ['-m']),
      _nvidia(),
      _amdLinux(),
    ]);
    final meminfo = results[0] as String?;
    final memory = meminfo == null
        ? (total: null, available: null)
        : parseLinuxMeminfo(meminfo);
    final gpu = _bestGpu([
      results[2] as ({String? name, int? memoryBytes, int? freeBytes}),
      _withoutFree(results[3] as ({String? name, int? memoryBytes})),
    ]);
    return HardwareSnapshot(
      architecture: normalizeArchitecture(results[1] as String?),
      totalMemoryBytes: memory.total,
      availableMemoryBytes: memory.available,
      gpuName: gpu.name,
      gpuMemoryBytes: gpu.memoryBytes,
      gpuFreeMemoryBytes: gpu.freeBytes,
    );
  }

  Future<HardwareSnapshot> _readMac() async {
    final results = await Future.wait<String?>([
      _stdout('sysctl', const ['-n', 'hw.memsize']),
      _stdout('uname', const ['-m']),
      _stdout('vm_stat', const []),
      _stdout('sysctl', const ['-n', 'machdep.cpu.brand_string']),
    ]);
    final architecture = normalizeArchitecture(results[1]);
    // Apple Silicon has an integrated GPU on unified memory: present, but no
    // dedicated video memory figure; its unified memory is labelled as such.
    final appleSilicon = architecture == 'arm64';
    final brand = results[3]?.trim();
    return HardwareSnapshot(
      architecture: architecture,
      gpuName: appleSilicon
          ? (brand != null && brand.isNotEmpty ? brand : 'Apple Silicon')
          : null,
      gpuSharesSystemMemory: appleSilicon,
      totalMemoryBytes:
          results[0] == null ? null : parseSingleInteger(results[0]!),
      availableMemoryBytes:
          results[2] == null ? null : parseMacVmStatAvailable(results[2]!),
    );
  }

  Future<HardwareSnapshot> _readWindows() async {
    final results = await Future.wait<Object?>([
      _stdout('powershell', const [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        windowsMemoryScript,
      ]),
      _nvidia(),
      _amdWindows(),
    ]);
    final cim = results[0] as String?;
    var memory = cim == null
        ? (total: null, available: null)
        : parseWindowsCimMemory(cim);
    if (memory.total == null) {
      final wmic = await _stdout('wmic', const [
        'ComputerSystem',
        'get',
        'TotalPhysicalMemory',
        '/value',
      ]);
      if (wmic != null) {
        memory = (total: parseWmicTotalMemory(wmic), available: null);
      }
    }
    final gpu = _bestGpu([
      results[1] as ({String? name, int? memoryBytes, int? freeBytes}),
      _withoutFree(results[2] as ({String? name, int? memoryBytes})),
    ]);
    // PROCESSOR_ARCHITEW6432 is set for 32-bit processes on 64-bit Windows.
    final arch = _environment['PROCESSOR_ARCHITEW6432'] ??
        _environment['PROCESSOR_ARCHITECTURE'];
    return HardwareSnapshot(
      architecture: normalizeArchitecture(arch),
      totalMemoryBytes: memory.total,
      availableMemoryBytes: memory.available,
      gpuName: gpu.name,
      gpuMemoryBytes: gpu.memoryBytes,
      gpuFreeMemoryBytes: gpu.freeBytes,
    );
  }
}

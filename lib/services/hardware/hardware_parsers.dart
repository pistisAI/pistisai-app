/// Pure parsers for the outputs the hardware probe reads (#1077).
///
/// Each parser returns null when the text does not contain the value, so a
/// surprising output degrades to `unknown` instead of throwing.
library;

import 'dart:convert';

final RegExp _whitespace = RegExp(r'\s+');

/// Normalises an architecture name (`uname -m`, `PROCESSOR_ARCHITECTURE`).
String? normalizeArchitecture(String? raw) {
  final value = raw?.trim().toLowerCase();
  if (value == null || value.isEmpty) return null;
  return value.split(_whitespace).first;
}

/// Linux `/proc/meminfo`: returns `(total, available)` in bytes.
///
/// `MemAvailable` exists since kernel 3.14; older kernels fall back to
/// `MemFree`.
({int? total, int? available}) parseLinuxMeminfo(String text) {
  int? readKiB(String key) {
    final match =
        RegExp('^$key:\\s+(\\d+)\\s*kB', multiLine: true).firstMatch(text);
    if (match == null) return null;
    final kib = int.tryParse(match.group(1)!);
    return kib == null ? null : kib * 1024;
  }

  return (
    total: readKiB('MemTotal'),
    available: readKiB('MemAvailable') ?? readKiB('MemFree'),
  );
}

/// A single integer on the first non-empty line, e.g. `sysctl -n hw.memsize`.
int? parseSingleInteger(String text) {
  for (final line in text.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    return int.tryParse(trimmed);
  }
  return null;
}

/// macOS `vm_stat`: free plus inactive pages, in bytes.
int? parseMacVmStatAvailable(String text) {
  final pageSize = int.tryParse(
    RegExp(r'page size of (\d+) bytes').firstMatch(text)?.group(1) ?? '',
  );
  if (pageSize == null) return null;
  int? pages(String label) => int.tryParse(
        RegExp('^$label:\\s+(\\d+)', multiLine: true)
                .firstMatch(text)
                ?.group(1) ??
            '',
      );
  final free = pages('Pages free');
  if (free == null) return null;
  final inactive = pages('Pages inactive') ?? 0;
  final speculative = pages('Pages speculative') ?? 0;
  return (free + inactive + speculative) * pageSize;
}

/// PowerShell probe output: line 1 total bytes (`Win32_ComputerSystem
/// .TotalPhysicalMemory`), line 2 free KiB (`Win32_OperatingSystem
/// .FreePhysicalMemory`).
({int? total, int? available}) parseWindowsCimMemory(String text) {
  final lines =
      text.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final total = lines.isNotEmpty ? int.tryParse(lines[0]) : null;
  final freeKiB = lines.length > 1 ? int.tryParse(lines[1]) : null;
  return (total: total, available: freeKiB == null ? null : freeKiB * 1024);
}

/// `wmic ComputerSystem get TotalPhysicalMemory /value` output.
int? parseWmicTotalMemory(String text) {
  final match = RegExp(r'TotalPhysicalMemory=(\d+)').firstMatch(text);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// `nvidia-smi --query-gpu=name,memory.total,memory.free
/// --format=csv,noheader,nounits` (both in MiB). A two-column line
/// (`name, total`) is still read; its free memory is then null.
///
/// Returns the GPU with the most total memory; `freeBytes` is the largest
/// free figure across all GPUs (what a model could still be loaded into).
({String? name, int? memoryBytes, int? freeBytes}) parseNvidiaSmi(String text) {
  String? bestName;
  int? bestBytes;
  int? bestFree;
  for (final line in text.split('\n')) {
    final parts = line.split(',');
    if (parts.length < 2) continue;
    final last = int.tryParse(parts.last.trim());
    if (last == null) continue;
    final prev =
        parts.length >= 3 ? int.tryParse(parts[parts.length - 2].trim()) : null;
    final int totalMib;
    final int? freeMib;
    final int nameParts;
    if (prev != null) {
      totalMib = prev;
      freeMib = last;
      nameParts = parts.length - 2;
    } else {
      totalMib = last;
      freeMib = null;
      nameParts = parts.length - 1;
    }
    final bytes = totalMib * 1024 * 1024;
    if (freeMib != null) {
      final free = freeMib * 1024 * 1024;
      if (bestFree == null || free > bestFree) bestFree = free;
    }
    if (bestBytes == null || bytes > bestBytes) {
      bestBytes = bytes;
      bestName = parts.sublist(0, nameParts).join(',').trim();
    }
  }
  return (name: bestName, memoryBytes: bestBytes, freeBytes: bestFree);
}

/// `rocm-smi --showmeminfo vram --json`: one object per card, with the total
/// in bytes under a key such as `VRAM Total Memory (B)` (a string number).
///
/// Returns the card with the most memory, or null memory when the output
/// carries no such key.
({String? name, int? memoryBytes}) parseRocmSmiVram(String text) {
  Object? decoded;
  try {
    decoded = jsonDecode(text);
  } catch (_) {
    return (name: null, memoryBytes: null);
  }
  if (decoded is! Map) return (name: null, memoryBytes: null);
  int? best;
  for (final card in decoded.values) {
    if (card is! Map) continue;
    for (final entry in card.entries) {
      final key = entry.key.toString();
      if (!key.startsWith('VRAM Total Memory')) continue;
      final bytes = int.tryParse(entry.value.toString().trim());
      if (bytes != null && bytes > 0 && (best == null || bytes > best)) {
        best = bytes;
      }
    }
  }
  return (name: best == null ? null : 'AMD GPU', memoryBytes: best);
}

/// Linux sysfs `mem_info_vram_total` (bytes), only for a card whose
/// `device/vendor` file says AMD (`0x1002`). Null for any other vendor.
int? parseAmdSysfsVramTotal({
  required String? vendor,
  required String? vramTotal,
}) {
  if (vendor == null || vramTotal == null) return null;
  if (vendor.trim().toLowerCase() != '0x1002') return null;
  final bytes = parseSingleInteger(vramTotal);
  return bytes != null && bytes > 0 ? bytes : null;
}

final RegExp _amdAdapterName =
    RegExp(r'\b(AMD|Radeon|ATI)\b', caseSensitive: false);

/// Windows PowerShell registry probe: one `DriverDesc|bytes` line per display
/// adapter, where `bytes` is `HardwareInformation.qwMemorySize` (a 64-bit
/// value, unlike `Win32_VideoController.AdapterRAM`, which wraps at 4 GB) and
/// is empty when the driver does not publish it.
///
/// Only AMD adapters are considered. The adapter with the most memory wins;
/// an AMD adapter without a usable size gives a name and null memory.
({String? name, int? memoryBytes}) parseWindowsAmdAdapters(String text) {
  String? bestName;
  int? bestBytes;
  String? namedOnly;
  for (final line in text.split('\n')) {
    final cut = line.lastIndexOf('|');
    if (cut < 0) continue;
    final name = line.substring(0, cut).trim();
    if (name.isEmpty || !_amdAdapterName.hasMatch(name)) continue;
    final bytes = int.tryParse(line.substring(cut + 1).trim());
    if (bytes == null || bytes <= 0) {
      namedOnly ??= name;
      continue;
    }
    if (bestBytes == null || bytes > bestBytes) {
      bestBytes = bytes;
      bestName = name;
    }
  }
  if (bestBytes != null) return (name: bestName, memoryBytes: bestBytes);
  return (name: namedOnly, memoryBytes: null);
}

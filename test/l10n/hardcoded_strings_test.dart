import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no hardcoded user-facing strings', () async {
    final hardcodedPatterns = [
      r"Text\('([^']+)'",
      r"tooltip:\s*'([^']+)'",
      r"labelText:\s*'([^']+)'",
      r"hintText:\s*'([^']+)'",
    ];

    final excludedPaths = [
      'build/',
      '.dart_tool/',
      'test/hardcoded_check.dart',
      'test/hardcoded_test_widget.dart',
      'test_hardcoded_temp.dart',
      'test/l10n/hardcoded_strings_test.dart',
      'test/widgets/debug_widget.dart',
      'lib/widgets/debug_widget.dart',
      'lib/widgets/standard_example.dart',
    ];

    final files = <String>[];
    
    final libDir = Directory('lib');
    final testDir = Directory('test');
    
    if (libDir.existsSync()) {
      await for (final entity in libDir.list()) {
        if (entity is File) files.add(entity.path);
      }
    }
    if (testDir.existsSync()) {
      await for (final entity in testDir.list()) {
        if (entity is File) files.add(entity.path);
      }
    }

    final foundHardcoded = <String>[];
    
    for (final file in files) {
      if (excludedPaths.any(file.contains)) continue;
      
      final content = await File(file).readAsString();
      
      for (final pattern in hardcodedPatterns) {
        final regex = RegExp(pattern);
        final matches = regex.allMatches(content);
        
        for (final match in matches) {
          final stringLiteral = match.group(1) ?? '';
          if (shouldSkipString(stringLiteral)) continue;
          foundHardcoded.add('$file:${match.start + 1}: "$stringLiteral"');
        }
      }
    }

    if (foundHardcoded.isNotEmpty) {
      fail('Found hardcoded user-facing strings:\n${foundHardcoded.join("\n")}\n'
          'Use AppLocalizations or extract to ARB file instead.');
    }
  });
}

bool shouldSkipString(String s) {
  if (s.isEmpty) return true;
  if (s.length <= 2) return true;
  if (s.contains(RegExp(r'^https?://'))) return true;
  if (s.contains(RegExp(r'^file://'))) return true;
  if (s.contains(RegExp(r'^[a-zA-Z0-9_.:/\\-]+$'))) return true;
  if (s.contains(RegExp(r'^#[0-9a-fA-F]{6}$'))) return true;
  if (s.startsWith('DEBUG:')) return true;
  if (s.startsWith('TODO:')) return true;
  if (s.startsWith('FIXME:')) return true;
  if (s.contains(RegExp(r'(?:^|_)[a-z]+(?:_[a-z]+)*$'))) return true;
  if (s.contains(RegExp(r'^[A-Z][A-Z0-9_]+$'))) return true;
  return false;
}

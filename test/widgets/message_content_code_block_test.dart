import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/components/message_content.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/message.dart';

Widget _host(String content,
    {Brightness brightness = Brightness.light,
    Locale locale = const Locale('en')}) {
  return MaterialApp(
    locale: locale,
    theme: ThemeData(brightness: brightness),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: SingleChildScrollView(
        child: MessageContent(
          message: Message.assistant(content: content, model: 'hermes-agent'),
        ),
      ),
    ),
  );
}

/// All leaf spans of the highlighted block text.
List<TextSpan> _leafSpans(WidgetTester tester) {
  final selectable = tester.widget<SelectableText>(
    find.byKey(const ValueKey('code_block_text')),
  );
  final out = <TextSpan>[];
  void walk(InlineSpan span) {
    if (span is TextSpan) {
      if (span.text != null) {
        out.add(span);
      }
      span.children?.forEach(walk);
    }
  }

  walk(selectable.textSpan!);
  return out;
}

Set<Color?> _colors(List<TextSpan> spans) =>
    spans.map((s) => s.style?.color).toSet();

void main() {
  const dartBlock =
      "Intro\n\n```dart\nvoid main() {\n  print('hi'); // note\n}\n```\n";
  const pythonBlock =
      '```python\ndef greet(name):\n    return "hi " + name  # note\n```\n';
  const jsonBlock = '```json\n{"a": 1, "b": "text", "c": true}\n```\n';

  for (final brightness in Brightness.values) {
    for (final entry in {
      'dart': dartBlock,
      'python': pythonBlock,
      'json': jsonBlock,
    }.entries) {
      testWidgets('${entry.key} block is highlighted (${brightness.name})',
          (tester) async {
        await tester.pumpWidget(_host(entry.value, brightness: brightness));
        expect(
            find.byKey(const ValueKey('code_block_language')), findsOneWidget);
        expect(find.text(entry.key), findsOneWidget);
        final spans = _leafSpans(tester);
        expect(spans.length, greaterThan(2));
        // Highlighting produces more than one distinct colour.
        expect(_colors(spans).length, greaterThan(1));
      });
    }
  }

  testWidgets('light and dark use different palettes', (tester) async {
    await tester.pumpWidget(_host(jsonBlock));
    final light = _colors(_leafSpans(tester));
    await tester.pumpWidget(_host(jsonBlock, brightness: Brightness.dark));
    await tester.pumpAndSettle();
    final dark = _colors(_leafSpans(tester));
    expect(light, isNot(equals(dark)));
  });

  testWidgets('copy button copies only that block', (tester) async {
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    await tester.pumpWidget(
      _host(
          'Before\n\n```python\nprint(1)\n```\n\nMiddle\n\n```json\n{"k": 2}\n```\n'),
    );
    final buttons = find.byKey(const ValueKey('code_block_copy'));
    expect(buttons, findsNWidgets(2));
    await tester.tap(buttons.last);
    await tester.pump();
    expect(clipboard, '{"k": 2}');
    expect(find.text('Code copied to the clipboard'), findsOneWidget);

    await tester.tap(buttons.first);
    await tester.pump();
    expect(clipboard, 'print(1)');
  });

  testWidgets('unknown or missing language falls back to plain monospace',
      (tester) async {
    await tester.pumpWidget(_host('```nosuchlang\nfoo bar\n```\n'));
    expect(find.text('nosuchlang'), findsOneWidget);
    var spans = _leafSpans(tester);
    expect(spans.map((s) => s.text).join(), 'foo bar');
    expect(_colors(spans).length, 1);
    expect(spans.first.style?.fontFamily, 'monospace');

    await tester.pumpWidget(_host('```\nplain text\n```\n'));
    spans = _leafSpans(tester);
    expect(spans.map((s) => s.text).join(), 'plain text');
    expect(find.byKey(const ValueKey('code_block_copy')), findsOneWidget);
  });

  testWidgets('inline code is unchanged', (tester) async {
    await tester.pumpWidget(_host('Use `flutter test` here **now**'));
    expect(find.byKey(const ValueKey('code_block_copy')), findsNothing);
  });

  testWidgets('copy tooltip is translated to French', (tester) async {
    await tester.pumpWidget(
      _host('```json\n{}\n```\n', locale: const Locale('fr')),
    );
    expect(find.byTooltip('Copier le code'), findsOneWidget);
  });
}

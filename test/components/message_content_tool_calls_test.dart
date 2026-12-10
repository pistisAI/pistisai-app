import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/components/message_content.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/message.dart';

Message _msg({List<Map<String, dynamic>> tools = const []}) {
  return Message.assistant(
    id: 'm1',
    content: 'Done.',
    model: 'hermes-agent',
    status: MessageStatus.sent,
    metadata: {
      if (tools.isNotEmpty) 'tool_calls': tools,
    },
  );
}

Future<void> _pump(WidgetTester tester, Message m) {
  return tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: MessageContent(message: m)),
    ),
  );
}

Map<String, dynamic> _done(String name) => {
      'name': name,
      'isCompleted': true,
      'isError': false,
      'emoji': '🔧',
      'duration': 0.4,
    };

Map<String, dynamic> _failed(String name) => {
      'name': name,
      'isCompleted': true,
      'isError': true,
      'emoji': '🔧',
      'duration': 0.2,
    };

Map<String, dynamic> _running(String name) => {
      'name': name,
      'isCompleted': false,
      'isError': false,
      'emoji': '🔧',
    };

void main() {
  const rowKey = ValueKey<String>('message-tool-calls-row');

  testWidgets('three completed calls collapse to one summary row', (
    tester,
  ) async {
    await _pump(
      tester,
      _msg(tools: [_done('web_search'), _done('read_file'), _done('shell')]),
    );

    expect(find.byKey(rowKey), findsOneWidget);
    expect(find.text('3 tool calls'), findsOneWidget);
    expect(find.text('web_search'), findsNothing);
    expect(find.text('read_file'), findsNothing);
    expect(find.text('shell'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
  });

  testWidgets('tap toggles the expanded cards', (tester) async {
    await _pump(
      tester,
      _msg(tools: [_done('web_search'), _done('read_file'), _done('shell')]),
    );

    await tester.tap(find.byKey(rowKey));
    await tester.pumpAndSettle();
    expect(find.text('web_search'), findsOneWidget);
    expect(find.text('read_file'), findsOneWidget);
    expect(find.text('shell'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsNWidgets(3));
    expect(find.byKey(rowKey), findsOneWidget);

    await tester.tap(find.byKey(rowKey));
    await tester.pumpAndSettle();
    expect(find.text('web_search'), findsNothing);
    expect(find.text('read_file'), findsNothing);
    expect(find.text('shell'), findsNothing);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
  });

  testWidgets('one failed call shows the danger marker while collapsed', (
    tester,
  ) async {
    await _pump(
      tester,
      _msg(tools: [_done('web_search'), _failed('read_file')]),
    );

    expect(find.byKey(rowKey), findsOneWidget);
    expect(find.text('2 tool calls (1 failed)'), findsOneWidget);
    expect(find.text('web_search'), findsNothing);
    expect(find.text('read_file'), findsNothing);
  });

  testWidgets('a running call shows the tool name instead of the count', (
    tester,
  ) async {
    await _pump(
      tester,
      _msg(tools: [_done('web_search'), _running('read_file')]),
    );

    expect(find.byKey(rowKey), findsOneWidget);
    expect(find.text('Running read_file…'), findsOneWidget);
    expect(find.text('2 tool calls'), findsNothing);
    expect(find.text('web_search'), findsNothing);
    expect(find.text('read_file'), findsNothing);
  });
}

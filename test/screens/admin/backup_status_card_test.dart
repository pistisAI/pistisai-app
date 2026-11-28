// Read-only backup status card in the Admin Center (#1122).
// The real BackupStatusService runs against a fake HTTP adapter, so the
// consent gate and the status-code mapping are exercised too.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/di/locator.dart' as di;
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/models/backup_status.dart';
import 'package:pistisai/services/backup_status_service.dart';
import 'package:pistisai/widgets/admin/backup_status_card.dart';

import '../../helpers/mock_services.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.statusCode, [this.body]);

  final int statusCode;
  final Map<String, dynamic>? body;
  int requests = 0;
  String? lastAuthorization;
  String? lastMethod;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests++;
    lastAuthorization = options.headers['Authorization'] as String?;
    lastMethod = options.method;
    return ResponseBody.fromString(
      jsonEncode(body ?? <String, dynamic>{}),
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _status({
  bool ready = true,
  List<String> reasons = const [],
  Map<String, dynamic>? last = const {
    'backupId': 'b1',
    'ageSeconds': 7300,
    'completedAt': '2026-11-28T10:00:00.000Z',
  },
  Map<String, dynamic> verification = const {'result': 'passed'},
  Map<String, dynamic>? lastAttempt,
}) =>
    {
      'success': true,
      'status': {
        'lastSuccessfulBackup': last,
        'lastVerification': verification,
        'retention': {'retentionDays': 30, 'maxBackups': 10},
        'backupCount': last == null ? 0 : 1,
        'restoreReadiness': {
          'ready': ready,
          'reasons': reasons,
          'restoreTested': false,
        },
        'instance': {
          'appVersion': '9.9.9',
          'environment': 'production',
          'databaseReachable': true,
          'services': ['api-backend'],
        },
        if (lastAttempt != null) 'lastAttempt': lastAttempt,
      },
    };

void main() {
  late _FakeAdapter adapter;

  Future<void> pumpCard(
    WidgetTester tester,
    _FakeAdapter fake, {
    bool cloudOn = true,
    Locale locale = const Locale('en'),
  }) async {
    adapter = fake;
    final auth = MockAuthService();
    await auth.login();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example.com/api'))
      ..httpClientAdapter = fake;
    di.serviceLocator.registerSingleton<BackupStatusService>(
      BackupStatusService(
        authService: auth,
        dio: dio,
        cloudAllowed: () async => cloudOn,
      ),
    );
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
            body: SingleChildScrollView(child: BackupStatusCard())),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() async {
    await di.serviceLocator.reset();
  });

  tearDown(() async {
    await di.serviceLocator.reset();
  });

  testWidgets('ready: shows yes, age and passed verification', (tester) async {
    await pumpCard(tester, _FakeAdapter(200, _status()));

    expect(find.text('Backups'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
    expect(find.text('2 h ago'), findsOneWidget);
    expect(find.text('Passed'), findsOneWidget);
    expect(adapter.lastMethod, 'GET');
    expect(adapter.lastAuthorization, 'Bearer mock_access_token');
    // Detail stays hidden until asked for.
    expect(find.byKey(const Key('backup-details')), findsNothing);
  });

  testWidgets('details expand on demand and show a recorded attempt',
      (tester) async {
    await pumpCard(
      tester,
      _FakeAdapter(
        200,
        _status(lastAttempt: {
          'at': DateTime.now()
              .subtract(const Duration(minutes: 5))
              .toUtc()
              .toIso8601String(),
          'ok': false,
          'reason': 'error',
        }),
      ),
    );

    await tester.tap(find.text('Show details'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('backup-details')), findsOneWidget);
    expect(find.text('30 days, up to 10 backups'), findsOneWidget);
    expect(find.text('9.9.9'), findsOneWidget);
    expect(find.text('production'), findsOneWidget);
    expect(find.text('Database reachable'), findsOneWidget);
    expect(
      find.textContaining('Failed 5 min ago: verification stopped'),
      findsOneWidget,
    );
    expect(find.textContaining('No trial restore'), findsOneWidget);
  });

  testWidgets('details say "Not recorded" when lastAttempt is absent',
      (tester) async {
    await pumpCard(tester, _FakeAdapter(200, _status()));
    await tester.tap(find.text('Show details'));
    await tester.pumpAndSettle();
    expect(find.text('Not recorded'), findsOneWidget);
  });

  testWidgets('not ready: shows no and the reason', (tester) async {
    await pumpCard(
      tester,
      _FakeAdapter(
        200,
        _status(
          ready: false,
          reasons: ['not_verified'],
          verification: const {'result': 'not_run'},
        ),
      ),
    );

    expect(find.byKey(const Key('backup-restore-ready')), findsOneWidget);
    expect(find.text('No'), findsOneWidget);
    expect(
        find.text('The latest backup has not been verified.'), findsOneWidget);
    expect(find.text('Not verified yet'), findsOneWidget);
  });

  testWidgets('empty: shows "No backup yet"', (tester) async {
    await pumpCard(
      tester,
      _FakeAdapter(
        200,
        _status(
          ready: false,
          reasons: ['no_backup'],
          last: null,
          verification: const {'result': 'not_run'},
        ),
      ),
    );

    expect(find.byKey(const Key('backup-empty')), findsOneWidget);
    expect(find.text('No backup yet'), findsOneWidget);
  });

  testWidgets('failed verification: maps the reason code (en)', (tester) async {
    await pumpCard(
      tester,
      _FakeAdapter(
        200,
        _status(
          ready: false,
          reasons: ['verification_failed'],
          verification: const {
            'result': 'failed',
            'reason': 'checksum_mismatch',
          },
        ),
      ),
    );

    expect(
      find.text('Failed: the backup file does not match its checksum'),
      findsOneWidget,
    );
    expect(find.text('The latest backup failed verification.'), findsOneWidget);
  });

  testWidgets('failed verification: French strings', (tester) async {
    await pumpCard(
      tester,
      _FakeAdapter(
        200,
        _status(
          ready: false,
          reasons: ['verification_failed'],
          verification: const {'result': 'failed', 'reason': 'file_missing'},
        ),
      ),
      locale: const Locale('fr'),
    );

    expect(find.text('Sauvegardes'), findsOneWidget);
    expect(find.text('Non'), findsOneWidget);
    expect(find.text('Échec : le fichier de sauvegarde est introuvable'),
        findsOneWidget);
  });

  testWidgets('forbidden (403): honest error, no status', (tester) async {
    await pumpCard(tester, _FakeAdapter(403));

    expect(find.byKey(const Key('backup-error')), findsOneWidget);
    expect(find.text('Your account is not allowed to see backup status.'),
        findsOneWidget);
    expect(find.text('Restore ready'), findsNothing);
  });

  testWidgets('unauthorized (401): honest error', (tester) async {
    await pumpCard(tester, _FakeAdapter(401));
    expect(
      find.text(
          'Your session has expired. Sign in again to see backup status.'),
      findsOneWidget,
    );
  });

  testWidgets('server error: network error state', (tester) async {
    await pumpCard(tester, _FakeAdapter(500));
    expect(
      find.text(
          'Backup status could not be loaded. Check the connection and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('cloud switch off: nothing is requested', (tester) async {
    await pumpCard(tester, _FakeAdapter(200, _status()), cloudOn: false);

    expect(adapter.requests, 0, reason: 'a blocked call must not leave');
    expect(find.byKey(const Key('backup-error')), findsOneWidget);
    expect(find.textContaining('Cloud services are off'), findsOneWidget);
  });

  testWidgets('refresh re-reads the status and offers no other action',
      (tester) async {
    await pumpCard(tester, _FakeAdapter(200, _status()));
    expect(adapter.requests, 1);

    await tester.tap(find.byTooltip('Refresh backup status'));
    await tester.pumpAndSettle();
    expect(adapter.requests, 2);

    // Only refresh and the details toggle: no backup or restore buttons.
    expect(find.byType(ElevatedButton), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  test('lastAttempt is optional when parsing', () {
    final without = BackupStatus.fromJson(
      (_status()['status'] as Map).cast<String, dynamic>(),
    );
    expect(without.lastAttempt, isNull);
    expect(without.restoreReady, isTrue);
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pistisai/l10n/app_localizations.dart';
import 'package:pistisai/services/account_deletion_service.dart';
import 'package:pistisai/services/auth_service.dart';
import 'package:pistisai/widgets/settings/account_deletion_tile.dart';

class _FakeAuth implements AuthService {
  _FakeAuth({bool signedIn = true})
      : isAuthenticated = ValueNotifier<bool>(signedIn);

  @override
  final ValueNotifier<bool> isAuthenticated;
  int logoutCalls = 0;

  @override
  Future<void> logout() async {
    logoutCalls++;
    isAuthenticated.value = false;
  }

  @override
  Future<String?> getValidatedAccessToken() async => 'token';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeService implements AccountDeletionService {
  _FakeService({this.error});

  final AccountDeletionException? error;
  int calls = 0;

  @override
  Future<void> deleteAccount() async {
    calls++;
    if (error != null) throw error!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester, {
  required _FakeAuth auth,
  required _FakeService service,
}) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: AccountDeletionTile(authService: auth, service: service),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder get _confirmButton =>
    find.widgetWithText(FilledButton, 'Delete my account');

Future<void> _openDialog(WidgetTester tester) async {
  await tester.tap(find.byType(ListTile));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hidden when signed out', (tester) async {
    await _pump(tester,
        auth: _FakeAuth(signedIn: false), service: _FakeService());
    expect(find.byType(ListTile), findsNothing);
    expect(find.text('Delete my account'), findsNothing);
  });

  testWidgets('shown when signed in and explains local data is kept',
      (tester) async {
    await _pump(tester, auth: _FakeAuth(), service: _FakeService());
    expect(find.byType(ListTile), findsOneWidget);
    await _openDialog(tester);
    expect(find.textContaining('cannot be undone'), findsOneWidget);
    expect(find.textContaining('does not delete data stored on this device'),
        findsOneWidget);
  });

  testWidgets('confirm button is disabled until the exact phrase is typed',
      (tester) async {
    final service = _FakeService();
    await _pump(tester, auth: _FakeAuth(), service: service);
    await _openDialog(tester);

    expect(tester.widget<FilledButton>(_confirmButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'delete my account');
    await tester.pump();
    expect(tester.widget<FilledButton>(_confirmButton).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'DELETE MY ACCOUNT');
    await tester.pump();
    expect(tester.widget<FilledButton>(_confirmButton).onPressed, isNotNull);
    expect(service.calls, 0);
  });

  testWidgets('success signs out and reports it', (tester) async {
    final auth = _FakeAuth();
    final service = _FakeService();
    await _pump(tester, auth: auth, service: service);
    await _openDialog(tester);
    await tester.enterText(find.byType(TextField), 'DELETE MY ACCOUNT');
    await tester.pump();
    await tester.tap(_confirmButton);
    await tester.pumpAndSettle();

    expect(service.calls, 1);
    expect(auth.logoutCalls, 1);
    expect(find.byType(AccountDeletionDialog), findsNothing);
    expect(find.textContaining('Your account was deleted'), findsOneWidget);
  });

  for (final entry in {
    AccountDeletionFailure.rateLimited: 'Too many deletion attempts',
    AccountDeletionFailure.unauthorized: 'sign-in is no longer valid',
    AccountDeletionFailure.subscriptionActive: 'Cancel your paid plan first',
    AccountDeletionFailure.network: 'Could not reach the server',
    AccountDeletionFailure.cloudOff: 'Cloud services are off',
    AccountDeletionFailure.server: 'HTTP 500',
  }.entries) {
    testWidgets('${entry.key.name} error is shown and user stays signed in',
        (tester) async {
      final auth = _FakeAuth();
      final service = _FakeService(
        error: AccountDeletionException(entry.key, detail: 'HTTP 500'),
      );
      await _pump(tester, auth: auth, service: service);
      await _openDialog(tester);
      await tester.enterText(find.byType(TextField), 'DELETE MY ACCOUNT');
      await tester.pump();
      await tester.tap(_confirmButton);
      await tester.pumpAndSettle();

      expect(service.calls, 1);
      expect(auth.logoutCalls, 0);
      expect(auth.isAuthenticated.value, isTrue);
      expect(find.byType(AccountDeletionDialog), findsOneWidget);
      expect(find.textContaining(entry.value), findsOneWidget);
      expect(find.textContaining('Your account was deleted'), findsNothing);
    });
  }

  group('AccountDeletionService', () {
    AccountDeletionService build(
      _Adapter adapter, {
      bool cloudOn = true,
    }) {
      final dio = Dio()..httpClientAdapter = adapter;
      return AccountDeletionService(
        authService: _FakeAuth(),
        dio: dio,
        cloudAllowed: () async => cloudOn,
      );
    }

    test('sends the exact phrase with a bearer token and succeeds on 200',
        () async {
      final adapter = _Adapter(200, {'success': true, 'deleted': true});
      await build(adapter).deleteAccount();
      expect(adapter.path, '/account/delete');
      expect(adapter.body, {'confirm': 'DELETE MY ACCOUNT'});
      expect(adapter.auth, 'Bearer token');
    });

    test('does not send anything while Cloud services is off', () async {
      final adapter = _Adapter(200, {'success': true, 'deleted': true});
      await expectLater(
        build(adapter, cloudOn: false).deleteAccount(),
        throwsA(isA<AccountDeletionException>().having(
            (e) => e.failure, 'failure', AccountDeletionFailure.cloudOff)),
      );
      expect(adapter.calls, 0);
    });

    test('a 200 without success true is not success', () async {
      await expectLater(
        build(_Adapter(200, {'ok': 1})).deleteAccount(),
        throwsA(isA<AccountDeletionException>()),
      );
    });

    test('maps 409 subscription_active, other 409s stay generic', () async {
      await expectLater(
        build(_Adapter(409, {'code': 'subscription_active'})).deleteAccount(),
        throwsA(isA<AccountDeletionException>().having((e) => e.failure,
            'failure', AccountDeletionFailure.subscriptionActive)),
      );
      await expectLater(
        build(_Adapter(409, {'code': 'other'})).deleteAccount(),
        throwsA(isA<AccountDeletionException>()
            .having((e) => e.failure, 'failure', AccountDeletionFailure.server)),
      );
    });

    test('maps 429 and 401', () async {
      await expectLater(
        build(_Adapter(429, {'error': 'x'})).deleteAccount(),
        throwsA(isA<AccountDeletionException>().having(
            (e) => e.failure, 'failure', AccountDeletionFailure.rateLimited)),
      );
      await expectLater(
        build(_Adapter(401, {'error': 'x'})).deleteAccount(),
        throwsA(isA<AccountDeletionException>().having(
            (e) => e.failure, 'failure', AccountDeletionFailure.unauthorized)),
      );
    });
  });
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.json);

  final int status;
  final Object json;
  int calls = 0;
  String? path;
  Object? body;
  String? auth;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls++;
    path = options.path;
    body = options.data;
    auth = options.headers['Authorization'] as String?;
    return ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/splash/data/startup_repository.dart';
import 'package:scoutly/features/splash/view_models/splash_view_model.dart';
import 'package:scoutly/models/user_model.dart';

UserModel _user(String role) => UserModel.fromJson({
      'id': 1,
      'name': 'x',
      'email': 'x@example.com',
      'phone': '',
      'role': role,
      'partner_id': 1,
    });

class _Startup implements StartupRepository {
  Future<bool> Function() session = () async => false;
  Future<bool> Function() saved = () async => false;
  Future<bool> Function() onboarding = () async => true;
  Map<String, Future<void> Function()> data = {};
  Future<void> Function() phone = () async {};

  @override
  UserModel? user;

  @override
  Future<bool> restoreSession() => session();
  @override
  Future<bool> restoreSavedUser() => saved();
  @override
  Future<bool> wasOnboardingSeen() => onboarding();
  @override
  Map<String, Future<void> Function()> get savedData => data;
  @override
  Future<void> allowMessages() => phone();
}

Future<bool> _never() => Completer<bool>().future;

void main() {
  late _Startup startup;
  setUp(() => startup = _Startup());

  Future<StartScreen> start({Future<void>? intro}) =>
      SplashViewModel(startup: startup).start(intro: intro ?? Future.value());

  test('without a session a new customer sees the introduction first',
      () async {
    startup.onboarding = () async => false;
    expect(await start(), StartScreen.onboarding);
    startup.onboarding = () async => true;
    expect(await start(), StartScreen.signIn);
  });

  test('each role starts on its own page, with its data', () async {
    for (final (role, screen) in [
      ('customer', StartScreen.home),
      ('partner', StartScreen.partnerDashboard),
      ('admin', StartScreen.adminDashboard),
    ]) {
      final loaded = <String>[];
      startup
        ..session = (() async => true)
        ..user = _user(role)
        ..data = {
          for (final name in ['a', 'b']) name: () async => loaded.add(name),
        };
      expect(await start(), screen);
      expect(loaded, ['a', 'b']);
    }
  });

  testWidgets('the question about messages is answered before the app opens',
      (tester) async {
    final answer = Completer<void>();
    startup
      ..session = (() async => true)
      ..user = _user('customer')
      ..phone = () => answer.future;
    StartScreen? screen;
    unawaited(start().then((value) => screen = value));
    // Home can ask for the location, and a phone shows one question at a time.
    await tester.pump(const Duration(seconds: 20));
    expect(screen, isNull);
    answer.complete();
    await tester.pump();
    expect(screen, StartScreen.home);

    startup.phone = () => throw StateError('no Firebase');
    unawaited(start().then((value) => screen = value));
    await tester.pump();
    expect(screen, StartScreen.home);
  });

  test('nobody is asked about messages without an account', () async {
    startup.phone = () => fail('asked');
    expect(await start(), StartScreen.signIn);
  });

  testWidgets('it waits until the intro was shown', (tester) async {
    final intro = Completer<void>();
    StartScreen? screen;
    unawaited(start(intro: intro.future).then((value) => screen = value));
    await tester.pump(const Duration(seconds: 1));
    expect(screen, isNull);
    intro.complete();
    await tester.pump();
    expect(screen, StartScreen.signIn);
  });

  testWidgets('a slow server leaves the saved account signed in',
      (tester) async {
    startup
      ..session = _never
      ..saved = (() async => true)
      ..user = _user('customer');
    StartScreen? screen;
    unawaited(start().then((value) => screen = value));
    await tester.pump(const Duration(seconds: 7));
    expect(screen, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(screen, StartScreen.home);
  });

  testWidgets('storage that does not answer does not stop the start',
      (tester) async {
    startup.onboarding = _never;
    StartScreen? screen;
    unawaited(start().then((value) => screen = value));
    await tester.pump(const Duration(seconds: 5));
    expect(screen, StartScreen.onboarding);

    startup
      ..session = (() => Future.error('broken'))
      ..onboarding = (() => Future.error('broken'));
    expect(await start(), StartScreen.onboarding);
  });

  testWidgets('saved data that does not load is skipped', (tester) async {
    startup
      ..session = (() async => true)
      ..user = _user('customer')
      ..data = {
        'broken': () => Future.error('broken'),
        'slow': () => Completer<void>().future,
      };
    StartScreen? screen;
    unawaited(start().then((value) => screen = value));
    await tester.pump(const Duration(seconds: 6));
    expect(screen, StartScreen.home);
  });
}

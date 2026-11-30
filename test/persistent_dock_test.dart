import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/global_widgets/app_shell.dart';
import 'package:scoutly/l10n/app_localizations.dart';

Widget _app(GlobalKey<NavigatorState> key, String initial) => MaterialApp(
      navigatorKey: key,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      navigatorObservers: [DockRouteObserver.instance],
      builder: (context, child) =>
          PersistentDockScope(navigatorKey: key, child: child!),
      initialRoute: initial,
      onGenerateRoute: (settings) => MaterialPageRoute(
        settings: settings,
        builder: (_) => Scaffold(body: Text('page ${settings.name}')),
      ),
    );

void main() {
  testWidgets('dock bar stays visible on screens opened from the tabs',
      (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_app(key, '/home'));
    await tester.pumpAndSettle();
    // The shell draws its own bar, so no extra one on the home route.
    expect(find.byType(AppDockBar), findsNothing);

    key.currentState!.push(MaterialPageRoute(
        builder: (_) => const Scaffold(body: Text('attraction'))));
    await tester.pumpAndSettle();
    expect(find.text('attraction'), findsOneWidget);
    expect(find.byType(AppDockBar), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('attraction'), findsNothing);
    expect(find.byType(AppDockBar), findsNothing);
    expect(AppShellTabController.pendingIndex.value, 4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no dock bar on sign-in screens', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(_app(key, '/auth'));
    await tester.pumpAndSettle();
    key.currentState!.pushNamed('/register');
    await tester.pumpAndSettle();
    expect(find.byType(AppDockBar), findsNothing);
  });
}

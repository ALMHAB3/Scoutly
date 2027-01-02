import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/admin/view_models/admin_dashboard_view_model.dart';
import 'package:scoutly/features/admin/views/admin_dashboard_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/user_model.dart';

import 'fakes.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ar'));
  late FakeDashboard fake;

  Future<void> open(WidgetTester tester) async {
    fake = FakeDashboard()
      ..user = const UserModel(
          id: 1, name: 'Admin', email: 'a@example.com', phone: '', role: 'admin')
      ..pending = ApiResult.success(2);
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ar'),
      home: AdminDashboardScreen(
          create: () => AdminDashboardViewModel(dashboard: fake)),
    ));
    await tester.pumpAndSettle();
  }

  Finder count(String number) => find.descendant(
      of: find.byKey(const ValueKey('admin-requests')),
      matching: find.text(number));

  testWidgets('a new request is told within a minute', (tester) async {
    await open(tester);
    expect(count('2'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(find.text(l10n.adminNewRequests), findsNothing);
    fake.pending = ApiResult.success(3);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(count('3'), findsOneWidget);
    expect(find.text(l10n.adminNewRequests), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('it is told at once when the administrator comes back',
      (tester) async {
    await open(tester);
    final app = tester.binding;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      app.handleAppLifecycleStateChanged(state);
    }
    fake.pending = ApiResult.success(3);
    fake.calls.clear();
    await tester.pump(const Duration(minutes: 5));
    expect(fake.calls, isEmpty);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      app.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    await tester.pump();
    expect(fake.calls, ['pending']);
    expect(find.text(l10n.adminNewRequests), findsOneWidget);
    await tester.pumpAndSettle();
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/currency_service.dart';
import 'package:scoutly/core/utils/price_format.dart';
import 'package:scoutly/features/chatbot/views/widgets/package_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/chat.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

final _now = DateTime.utc(2026, 12, 1, 10);

Widget _app(Widget child) => CurrencyScope(
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CurrencyService.instance.selectCode('USD');
  });

  test('ChatMessage keeps old saved messages and round-trips a package', () {
    final old = ChatMessage.fromJson({
      'text': 'Hello',
      'is_user': false,
      'timestamp': '2026-11-01T10:00:00.000',
      'is_itinerary': false,
      'itinerary_data': null,
      'is_saved_itinerary': false,
    });
    expect(old.packageData, isNull);
    expect(old.travelPackage, isNull);
    expect(old.toJson().containsKey('package_data'), isFalse);

    final withPackage = ChatMessage(
      text: 'Is this right?',
      isUser: false,
      timestamp: _now,
      packageData:
          packageJson([packageItem('hotel', price: 268.8)], total: 268.8),
    );
    final restored = ChatMessage.fromJson(withPackage.toJson());
    expect(restored.travelPackage!.items.single.type, 'hotel');
    expect(restored.travelPackage!.total, 268.8);
  });

  for (final (name, items) in [
    ('flight only', [packageItem('flight', price: 321.12)]),
    ('hotel only', [packageItem('hotel', price: 268.8)]),
    (
      'full trip',
      [
        packageItem('flight', price: 321.12),
        packageItem('flight', price: 100, id: 8),
        packageItem('hotel', price: 268.8),
        packageItem('car', price: 134),
        packageItem('visa'),
      ]
    ),
  ]) {
    testWidgets('package card shows exactly the chosen services: $name',
        (tester) async {
      var confirmed = 0;
      var changed = 0;
      await tester.pumpWidget(_app(PackageCard(
        proposal: package(items),
        clock: () => _now,
        onConfirm: () => confirmed++,
        onChange: () => changed++,
      )));
      for (final type in ['flight', 'hotel', 'car', 'visa']) {
        expect(find.text('$type summary'),
            findsNWidgets(items.where((item) => item['type'] == type).length),
            reason: '$name / $type');
      }
      if (items.any((item) => item['type'] == 'visa')) {
        expect(find.text('Price set by the partner'), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('package-confirm')));
      await tester.tap(find.byKey(const ValueKey('package-change')));
      expect(confirmed, 1);
      expect(changed, 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('expired prices disable Confirm and offer a refresh',
      (tester) async {
    var confirmed = 0;
    var refreshed = 0;
    await tester.pumpWidget(_app(PackageCard(
      proposal: package([packageItem('hotel', price: 268.8)],
          expires: _now.subtract(const Duration(minutes: 1))),
      clock: () => _now,
      onConfirm: () => confirmed++,
      onChange: () {},
      onRefresh: () => refreshed++,
    )));
    expect(find.byKey(const ValueKey('package-expired')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('package-confirm')));
    await tester.tap(find.byKey(const ValueKey('package-refresh')));
    expect(confirmed, 0);
    expect(refreshed, 1);
  });

  testWidgets('arabic card renders right to left', (tester) async {
    await tester.pumpWidget(CurrencyScope(
      child: MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PackageCard(
            proposal: package(
                [packageItem('hotel', price: 268.8), packageItem('visa')]),
            clock: () => _now,
            onConfirm: () {},
            onChange: () {},
          ),
        ),
      ),
    ));
    expect(find.text('باقتك السياحية'), findsOneWidget);
    expect(find.text('السعر يحدده الشريك'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('باقتك السياحية'))),
      TextDirection.rtl,
    );
  });
}

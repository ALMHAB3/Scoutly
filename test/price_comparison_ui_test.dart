import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/price_comparison.dart';
import 'package:scoutly/global_widgets/price_comparison_controls.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/exchange_rates.dart';

final _now = DateTime.utc(2026, 11, 1, 12);
PriceComparison _comparison() => PriceComparison(
      clock: () => _now,
      loadRates: () async => ExchangeRates(
        fetchedAt: _now,
        rates: {'EUR': ExchangeRate(0.5, _now)},
      ),
    );

void main() {
  testWidgets('invalid budget does not silently remove an active filter',
      (tester) async {
    final c = _comparison();
    double? budget = 100;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
          body: PriceComparisonControls(
        comparison: c,
        sourceCurrencies: const ['EUR'],
        unpricedCount: 0,
        showBudget: true,
        budget: budget,
        onBudgetChanged: (value) => budget = value,
      )),
    ));
    await tester.enterText(find.byType(TextFormField), '-20');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(budget, 100);
    expect(find.text('Enter a valid amount ≥0'), findsOneWidget);
    expect(tester.takeException(), isNull);
    c.dispose();
  });
}

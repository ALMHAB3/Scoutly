import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/trips/logic/trips_controller.dart';
import 'package:scoutly/features/trips/presentation/screens/trip_item_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/trip_model.dart';

void main() {
  testWidgets('a flight trip shows its Arabic route and the exact amount paid',
      (tester) async {
    final start = DateTime(2026, 12, 15, 9);
    final flight = TripModel(
      id: 1,
      originCode: 'MRA',
      originCity: 'Misrata',
      destinationCode: 'MJI',
      destinationCity: 'Tripoli',
      departureDate: start,
      flightNumber: 'TE-1',
      isDirect: true,
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: SingleChildScrollView(
            child: TripItemCard(
              item: TripItem(
                kind: TripKind.flight,
                title: 'Misrata → Tripoli',
                subtitle: 'MRA → MJI',
                start: start,
                end: start.add(const Duration(hours: 1)),
                status: TripTab.upcoming,
                price: 230.40,
                flight: flight,
              ),
              isDark: false,
              l10n: AppLocalizations.of(context),
              onTap: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pump();

    expect(find.text('من مصراتة إلى طرابلس'), findsOneWidget);
    expect(find.text('Misrata → Tripoli'), findsNothing);
    expect(find.textContaining('230.40'), findsOneWidget);
  });
}

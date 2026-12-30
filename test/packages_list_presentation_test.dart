import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/view_models/offers_view_model.dart';
import 'package:scoutly/features/home/views/packages_list_screen.dart';
import 'package:scoutly/features/home/views/widgets/travel_offer_card.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/travel_package_model.dart';

TravelPackage _offer(String id, bool featured, String category) =>
    TravelPackage(
      id: id,
      title: id,
      location: 'Tripoli',
      country: 'Libya',
      description: '',
      imageUrl: '',
      pricePerPerson: id == 'Featured old town' ? 815 : (featured ? 640 : 460),
      flightPricePerPerson: 280,
      hotelPricePerNight: 107,
      durationNights: 5,
      rating: 0,
      reviewCount: 0,
      gradient: const LinearGradient(colors: [Colors.teal, Colors.blueGrey]),
      icon: Icons.location_city,
      highlights: const [],
      isFeatured: featured,
      category: category,
    );

void main() {
  testWidgets(
      'offers list presents all shared cards, featured first, and filters',
      (tester) async {
    final offers = [
      _offer('Standard coastal stay', false, 'beach'),
      _offer('Featured old town', true, 'cultural'),
      _offer('Featured mountain stay', true, 'mountain'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PackagesListScreen(
          args:
              PackagesListArgs(kind: PackagesListKind.deals, packages: offers),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TravelOfferCard), findsNWidgets(3));
    expect(find.text('Featured old town'), findsOneWidget);
    expect(find.text('Featured mountain stay'), findsOneWidget);
    expect(find.text('Standard coastal stay'), findsOneWidget);
    expect(
      tester
          .widget<TravelOfferCard>(find.byType(TravelOfferCard).first)
          .package
          .id,
      'Featured mountain stay',
    );

    final category = find.text('Mountain');
    await tester.tap(category);
    await tester.pumpAndSettle();
    expect(find.byType(TravelOfferCard), findsOneWidget);
    expect(find.text('Featured mountain stay'), findsOneWidget);
    expect(find.text('Featured old town'), findsNothing);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/presentation/widgets/travel_offer_card.dart';
import 'package:scoutly/features/trips/presentation/widgets/offer_price.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/travel_package_model.dart';

TravelPackage _package({
  required String id,
  required bool featured,
  double? originalPrice,
  String category = 'city',
}) =>
    TravelPackage(
      id: id,
      title: 'Coastal escape',
      location: 'Valletta',
      country: 'Malta',
      titleAr: 'إقامة ساحلية',
      locationAr: 'فاليتا',
      countryAr: 'مالطا',
      description: '',
      imageUrl: '',
      pricePerPerson: 734,
      originalPricePerPerson: originalPrice,
      flightPricePerPerson: 281,
      hotelPricePerNight: 113,
      durationNights: 4,
      rating: 0,
      reviewCount: 0,
      gradient: const LinearGradient(colors: [Colors.teal, Colors.blueGrey]),
      icon: Icons.location_city,
      highlights: const [],
      isFeatured: featured,
      category: category,
    );

Widget _app({required Widget child, Locale locale = const Locale('en')}) =>
    MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 340, height: 310, child: child),
        ),
      ),
    );

void main() {
  testWidgets('offer card makes destination, bundle and price clear',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(
      _app(
        child: TravelOfferCard(
          package: _package(id: 'coast', featured: true),
          onTap: () => tapped = true,
        ),
      ),
    );

    expect(find.text('Coastal escape'), findsOneWidget);
    expect(find.text('Valletta, Malta'), findsOneWidget);
    expect(find.text('Flights'), findsOneWidget);
    expect(find.textContaining('Hotels'), findsOneWidget);
    expect(find.textContaining('734'), findsOneWidget);
    expect(find.textContaining('Featured offer'), findsOneWidget);
    expect(find.text('0.0'), findsNothing,
        reason: 'A zero rating is not presented as a promotional signal.');

    await tester.tap(find.byType(TravelOfferCard));
    expect(tapped, isTrue);
  });

  testWidgets('offer card shows the discount', (tester) async {
    final offer = _package(id: 'coast', featured: true, originalPrice: 1000);
    await tester.pumpWidget(
      _app(child: TravelOfferCard(package: offer, onTap: () {})),
    );
    expect(offer.discountPercent, greaterThan(0));
    expect(find.byType(DiscountBadge), findsOneWidget);
  });

  testWidgets('offer card uses Arabic destination copy and RTL direction',
      (tester) async {
    await tester.pumpWidget(
      _app(
        locale: const Locale('ar'),
        child: TravelOfferCard(
          package: _package(id: 'coast', featured: false),
          onTap: () {},
        ),
      ),
    );

    expect(find.text('إقامة ساحلية'), findsOneWidget);
    expect(find.text('فاليتا، مالطا'), findsOneWidget);
    expect(find.text('رحلات جوية'), findsOneWidget);
    expect(Directionality.of(tester.element(find.byType(TravelOfferCard))),
        TextDirection.rtl);
  });
}

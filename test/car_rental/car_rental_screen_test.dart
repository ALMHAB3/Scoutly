import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:scoutly/core/api/api_client.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/car_rental/data/cars_repository.dart';
import 'package:scoutly/features/car_rental/view_models/cars_view_model.dart';
import 'package:scoutly/features/car_rental/views/car_rental_screen.dart';
import 'package:scoutly/global_widgets/place_suggestions.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _car(String id, String brand, String model, String city) =>
    {
      'id': id,
      'brand': brand,
      'model': model,
      'category': 'economy',
      'year': 2024,
      'price_per_day': 40,
      'seats': 5,
      'city': city,
      'pickup_location': city,
      'available_vehicles': 2,
    };

class _Inventory implements HttpClientAdapter {
  final cities = <String>[];
  static final cars = [
    _car('1', 'Toyota', 'Corolla', 'Misrata'),
    _car('2', 'Kia', 'Picanto', 'Misrata'),
    {
      ..._car('3', 'Hyundai', 'Tucson', 'Benghazi'),
      'photo_credit': 'Salem',
      'photo_licence': 'CC BY',
    },
  ];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final city = options.queryParameters['city']?.toString() ?? '';
    if (options.path == '/inventory/car') cities.add(city);
    return ResponseBody.fromString(
      jsonEncode({
        'items': cars.where((car) => car['city'] == city).toList(),
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Misrata extends CurrentLocationService {
  const _Misrata();
  @override
  Future<CurrentPlace> getCurrentPlace() async => CurrentPlace(
        position: Position(
          longitude: 15.0610,
          latitude: 32.3250,
          timestamp: DateTime(2026),
          accuracy: 1,
          altitude: 0,
          altitudeAccuracy: 1,
          heading: 0,
          headingAccuracy: 1,
          speed: 0,
          speedAccuracy: 1,
        ),
        city: 'Misrata',
      );
}

class _NoLocation extends CurrentLocationService {
  const _NoLocation();
  @override
  Future<CurrentPlace> getCurrentPlace() async =>
      throw const CurrentLocationException(
          CurrentLocationError.permissionDenied);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Inventory server;
  final field = find.byKey(const ValueKey('car-search-field'));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    server = _Inventory();
    ApiClient.instance.httpClientAdapterForTesting = server;
  });

  Future<void> open(WidgetTester tester,
      {CurrentLocationService location = const _Misrata()}) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CarRentalScreen(
          create: () =>
              CarsViewModel(cars: CarsRepository(location: location))),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('one field filters the cars while typing', (tester) async {
    await open(tester);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Toyota Corolla'), findsOneWidget);
    expect(find.text('Kia Picanto'), findsOneWidget);

    await tester.enterText(field, 'تويوتا');
    await tester.pumpAndSettle();
    expect(find.text('Toyota Corolla'), findsOneWidget);
    expect(find.text('Kia Picanto'), findsNothing);

    await tester.enterText(field, 'zzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('لا توجد نتائج'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('car-search-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Kia Picanto'), findsOneWidget);
    expect(server.cities, ['Misrata']);
  });

  testWidgets('picking a city loads its cars; clearing returns home',
      (tester) async {
    await open(tester);
    await tester.enterText(field, 'بنغ');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('car-city-Benghazi')));
    await tester.pumpAndSettle();
    expect(find.text('Hyundai Tucson'), findsOneWidget);
    expect(find.text('Toyota Corolla'), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, 'بنغازي');

    await tester.tap(find.byKey(const ValueKey('car-search-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Toyota Corolla'), findsOneWidget);
    expect(server.cities, ['Misrata', 'Benghazi', 'Misrata']);
  });

  testWidgets('cities are offered from the first letter, as for hotels',
      (tester) async {
    await open(tester);
    await tester.enterText(field, 'س');
    await tester.pumpAndSettle();
    final offers = find.descendant(
        of: find.byType(PlaceSuggestions), matching: find.byType(ListTile));
    expect(offers, findsNWidgets(3));
    for (final name in ['سوسة', 'سرت', 'سبها']) {
      expect(find.descendant(of: offers, matching: find.text(name)),
          findsOneWidget);
    }
    expect(find.text('ليبيا'), findsNWidgets(3));

    await tester.tap(find.text('سوسة'));
    await tester.pumpAndSettle();
    expect(offers, findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, 'سوسة');
    expect(find.textContaining('في سوسة'), findsOneWidget);
    expect(server.cities, ['Misrata', 'Susa']);
  });

  testWidgets('a city can be searched without location permission',
      (tester) async {
    await open(tester, location: const _NoLocation());
    await tester.enterText(field, 'misrata');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Toyota Corolla'), findsOneWidget);
  });

  testWidgets('the filter button opens filters without a drop-off place',
      (tester) async {
    await open(tester);
    await tester.enterText(field, 'بنغ');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('car-filters-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('car-pickup-city')), findsOneWidget);
    expect(find.text('موقع التسليم'), findsNothing);
    expect(find.text('عرض 2 نتائج'), findsOneWidget);
  });

  testWidgets("uses the customer's current city on open", (tester) async {
    await open(tester);

    // Customers only see cars of the city they are in.
    expect(server.cities, ['Misrata']);
    expect(find.text('مصراتة'), findsOneWidget);
  });

  testWidgets('names the photographer only when there is one', (tester) async {
    await open(tester);
    expect(find.textContaining('Photo:'), findsNothing);

    await tester.enterText(field, 'بنغ');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('car-city-Benghazi')));
    await tester.pumpAndSettle();
    expect(find.text('Photo: Salem (CC BY)'), findsOneWidget);
  });
}

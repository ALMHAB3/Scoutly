import 'package:flutter/foundation.dart';
import '../../../core/services/api_service.dart';
import '../../../core/utils/geo_distance.dart';
import '../../../models/car_model.dart';
import 'car_text_search.dart';

class CarSearchParams {
  /// Pickup location; empty = every location (the Browse list).
  final String city;
  final DateTime pickupDate;
  final DateTime returnDate;

  const CarSearchParams({
    required this.city,
    required this.pickupDate,
    required this.returnDate,
  });

  /// Rental days, counted like the server (calendar days between the UTC
  /// dates of pickup and drop-off, at least one), so totals always match.
  int get days {
    final a = pickupDate.toUtc();
    final b = returnDate.toUtc();
    final d = DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;
    return d.clamp(1, 999);
  }

  CarSearchParams copyWith({
    String? city,
    DateTime? pickupDate,
    DateTime? returnDate,
  }) =>
      CarSearchParams(
        city: city ?? this.city,
        pickupDate: pickupDate ?? this.pickupDate,
        returnDate: returnDate ?? this.returnDate,
      );

  /// Default pickup/drop-off time of day.
  static const defaultHour = 10;

  /// Tomorrow at 10:00 for three days.
  static CarSearchParams initial({String city = ''}) {
    final now = DateTime.now();
    final pickup = DateTime(now.year, now.month, now.day + 1, defaultHour);
    return CarSearchParams(
      city: city,
      pickupDate: pickup,
      returnDate:
          DateTime(pickup.year, pickup.month, pickup.day + 3, defaultHour),
    );
  }
}

/// Feature filters offered on the Search & Filters screen.
enum CarFeature { automatic, ac, gps, bluetooth }

bool carHasFeature(CarModel car, CarFeature feature) => switch (feature) {
      CarFeature.automatic => car.transmission == 'automatic',
      CarFeature.ac => car.hasAC,
      CarFeature.gps =>
        car.hasGPS || car.features.any((f) => f.toLowerCase().contains('gps')),
      CarFeature.bluetooth => car.hasBluetooth ||
          car.features.any((f) {
            final text = f.toLowerCase();
            return text.contains('bluetooth') || text.contains('بلوتوث');
          }),
    };

/// Client-side filters applied to the cars of the chosen location.
@immutable
class CarFilters {
  final String carType;

  /// Daily price bounds in USD (the provider's currency); null = no bound.
  final double? minPricePerDay;
  final double? maxPricePerDay;
  final Set<CarFeature> features;

  const CarFilters({
    this.carType = 'all',
    this.minPricePerDay,
    this.maxPricePerDay,
    this.features = const {},
  });

  CarFilters copyWith({
    String? carType,
    double? minPricePerDay,
    double? maxPricePerDay,
    bool clearPrice = false,
    Set<CarFeature>? features,
  }) =>
      CarFilters(
        carType: carType ?? this.carType,
        minPricePerDay:
            clearPrice ? null : (minPricePerDay ?? this.minPricePerDay),
        maxPricePerDay:
            clearPrice ? null : (maxPricePerDay ?? this.maxPricePerDay),
        features: features ?? this.features,
      );

  bool matches(CarModel car) {
    if (car.availableVehicles < 1) return false;
    if (carType != 'all' && car.type != carType) return false;
    if (minPricePerDay != null && car.pricePerDay < minPricePerDay! - 0.001) {
      return false;
    }
    if (maxPricePerDay != null && car.pricePerDay > maxPricePerDay! + 0.001) {
      return false;
    }
    return features.every((feature) => carHasFeature(car, feature));
  }
}

/// The city whose cars are shown (the customer's own, or one they searched
/// for) and the customer's position when known. Nearest cars come first.
@immutable
class CustomerLocation {
  final String city;
  final double? latitude;
  final double? longitude;

  const CustomerLocation({
    required this.city,
    this.latitude,
    this.longitude,
  });
}

class CarController extends ChangeNotifier {
  CarSearchParams searchParams;
  CarFilters filters = const CarFilters();
  CustomerLocation? customer;
  List<CarModel> results = [];
  bool isLoading = false;
  bool loadFailed = false;
  CarModel? selectedCar;

  /// Text typed in the search field: a car or rental company name.
  String query = '';

  CarController({CarSearchParams? params})
      : searchParams = params ?? CarSearchParams.initial();

  /// Cars of the city that match the typed text, before the filters.
  List<CarModel> get searchedResults => query.trim().isEmpty
      ? results
      : results.where((car) => carMatchesText(car, query)).toList();

  /// Results after the text and the filters: the Browse list.
  List<CarModel> get filteredResults =>
      searchedResults.where(filters.matches).toList(growable: false);

  void setQuery(String value) {
    query = value;
    notifyListeners();
  }

  /// Back to no city, when the customer's own is unknown.
  void clearLocation() {
    customer = null;
    results = [];
    isLoading = false;
    loadFailed = false;
    notifyListeners();
  }

  /// Loads the cars of the location's city. A slower answer for a city the
  /// customer has since left is dropped.
  Future<void> loadFor(CustomerLocation location) async {
    customer = location;
    results = [];
    searchParams = searchParams.copyWith(city: location.city);
    isLoading = true;
    loadFailed = false;
    notifyListeners();
    try {
      final cars = await ApiService.instance.searchCars(city: location.city);
      if (!identical(customer, location)) return;
      results = carsInCustomerCity(cars, location)
          .where((car) => car.vehicleType != 'rental_office')
          .toList();
    } catch (_) {
      if (!identical(customer, location)) return;
      results = [];
      loadFailed = true;
    }
    isLoading = false;
    notifyListeners();
  }

  /// Only cars listed in the location's city (never other cities), with
  /// their distance from the customer; nearest first, then best rated.
  static List<CarModel> carsInCustomerCity(
    Iterable<CarModel> cars,
    CustomerLocation location,
  ) {
    final city = location.city.trim().toLowerCase();
    final inCity = <CarModel>[];
    for (final car in cars) {
      final carCity =
          (car.city.isNotEmpty ? car.city : car.pickupLocation).trim();
      if (carCity.toLowerCase() != city) continue;
      final distance = distanceMeters(
        fromLatitude: location.latitude,
        fromLongitude: location.longitude,
        toLatitude: car.latitude,
        toLongitude: car.longitude,
      );
      inCity.add(distance == null ? car : car.withDistanceMeters(distance));
    }
    inCity.sort((a, b) {
      final da = a.distanceMeters, db = b.distanceMeters;
      if (da != null && db != null && da != db) return da.compareTo(db);
      if (da != null && db == null) return -1;
      if (da == null && db != null) return 1;
      final byRating = b.rating.compareTo(a.rating);
      return byRating != 0 ? byRating : a.pricePerDay.compareTo(b.pricePerDay);
    });
    return inCity;
  }

  /// Adopts the dates and filters chosen on the Search & Filters screen.
  void apply({required CarSearchParams params, required CarFilters filters}) {
    searchParams = params;
    this.filters = filters;
    notifyListeners();
  }

  void setCarType(String type) {
    filters = filters.copyWith(carType: type);
    notifyListeners();
  }

  void selectCar(CarModel car) {
    selectedCar = car;
    notifyListeners();
  }
}

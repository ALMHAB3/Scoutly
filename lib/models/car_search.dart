import 'car_model.dart';

/// Where and when a car is picked up and brought back.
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

  /// The return moves to the day after a pickup that is not before it.
  CarSearchParams withPickup(DateTime pickup) => copyWith(
        pickupDate: pickup,
        returnDate: returnDate.isAfter(pickup)
            ? returnDate
            : DateTime(pickup.year, pickup.month, pickup.day + 1, pickup.hour,
                pickup.minute),
      );

  /// Null when [back] is not after the pickup.
  CarSearchParams? withReturn(DateTime back) =>
      back.isAfter(pickupDate) ? copyWith(returnDate: back) : null;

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

/// Feature filters offered on the filters page.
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

/// Filters applied to the cars of the chosen city.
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

  /// Whether more than the type of the car is filtered.
  bool get isNarrow =>
      minPricePerDay != null || maxPricePerDay != null || features.isNotEmpty;

  CarFilters withType(String type) => CarFilters(
        carType: type,
        minPricePerDay: minPricePerDay,
        maxPricePerDay: maxPricePerDay,
        features: features,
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

/// What the filters page hands back.
typedef CarFilterChoice = ({CarSearchParams params, CarFilters filters});

/// The car whose page is opened, and the dates it is wanted for.
typedef CarChoice = ({CarModel car, CarSearchParams params});

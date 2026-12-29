import 'package:latlong2/latlong.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/flight_model.dart';
import '../data/transfers_repository.dart';

enum TaxiStop { pickup, destination }

/// Where a ride starts or ends.
class TaxiPlace {
  const TaxiPlace(this.text, {this.point, this.city});

  /// A typed place. A supported city also has a point on the map.
  factory TaxiPlace.typed(String text) {
    final airport = AirportOption.byCity(text.trim());
    final point = airport?.coordinates;
    return TaxiPlace(
      text,
      point: point == null ? null : LatLng(point.$1, point.$2),
      city: airport?.city,
    );
  }

  /// What the field shows.
  final String text;
  final LatLng? point;

  /// The supported city of the place, which partners' rides start from.
  final String? city;

  TaxiPlace named(String text) => TaxiPlace(text, point: point, city: city);
}

/// Everything a ride is searched with.
class TaxiRoute {
  const TaxiRoute({
    required this.pickup,
    required this.destination,
    required this.pickupTime,
    required this.passengers,
  });

  final TaxiPlace pickup;
  final TaxiPlace destination;
  final DateTime pickupTime;
  final int passengers;

  String get from => pickup.text.trim();
  String get to => destination.text.trim();
}

/// The first step of a taxi booking: from where to where, when, and for how
/// many people.
class TaxiRouteViewModel extends ViewModel {
  TaxiRouteViewModel({
    String? from,
    String? to,
    TransfersRepository transfers = const TransfersRepository(),
    DateTime Function() now = DateTime.now,
  })  : _transfers = transfers,
        _pickup = TaxiPlace.typed(from?.trim() ?? ''),
        _destination = TaxiPlace.typed(to?.trim() ?? ''),
        _pickupTime = now().add(const Duration(days: 3));

  final TransfersRepository _transfers;

  TaxiPlace get pickup => _pickup;
  TaxiPlace _pickup;

  TaxiPlace get destination => _destination;
  TaxiPlace _destination;

  /// Whether the pickup is where the customer is.
  bool get isPickupHere => _pickupHere;
  bool _pickupHere = false;

  /// The stop that a tap on the map sets.
  TaxiStop get target => _target;
  TaxiStop _target = TaxiStop.destination;

  bool get isLocating => _locating;
  bool _locating = false;

  DateTime get pickupTime => _pickupTime;
  DateTime _pickupTime;

  int get passengers => _passengers;
  int _passengers = 1;

  /// Null while a stop is missing.
  TaxiRoute? get route =>
      _pickup.text.trim().isEmpty || _destination.text.trim().isEmpty
          ? null
          : TaxiRoute(
              pickup: _pickup,
              destination: _destination,
              pickupTime: _pickupTime,
              passengers: _passengers,
            );

  /// The straight line between the stops.
  double? get distanceKm {
    final from = _pickup.point, to = _destination.point;
    if (from == null || to == null) return null;
    return const Distance().as(LengthUnit.Meter, from, to) / 1000;
  }

  /// Rough driving time: the straight line × 1.3 for the roads, at ~35 km/h
  /// in town and ~80 km/h between cities.
  int? get driveMinutes {
    final km = distanceKm;
    if (km == null) return null;
    return (km * 1.3 / (km > 30 ? 80 : 35) * 60).round().clamp(1, 1440);
  }

  void type(TaxiStop stop, String text) {
    final place = TaxiPlace.typed(text);
    if (stop == TaxiStop.pickup) {
      _pickup = place;
      _pickupHere = false;
    } else {
      _destination = place;
    }
    notifyListeners();
  }

  void swap() {
    final pickup = _pickup;
    _pickup = _destination;
    _destination = pickup;
    _pickupHere = false;
    notifyListeners();
  }

  /// The next tap on the map sets [stop].
  void aimAt(TaxiStop stop) {
    _target = stop;
    notifyListeners();
  }

  /// A tap on the map.
  Future<void> choose(LatLng point) => _place(_target, point);

  /// Starts where the customer is. Tells why when they cannot be found.
  Future<CurrentLocationError?> useMyLocation() async {
    if (_locating) return null;
    _locating = true;
    notifyListeners();
    try {
      final position = await _transfers.position();
      await _place(
        TaxiStop.pickup,
        LatLng(position.latitude, position.longitude),
        here: true,
      );
      return null;
    } on CurrentLocationException catch (error) {
      return error.reason;
    } catch (_) {
      return CurrentLocationError.unableToDetermine;
    } finally {
      _locating = false;
      notifyListeners();
    }
  }

  /// Sets [stop] to [point]; its address follows once it is known.
  Future<void> _place(TaxiStop stop, LatLng point, {bool here = false}) async {
    final city = AirportOption.nearestTo(point.latitude, point.longitude)?.city;
    final old = stop == TaxiStop.pickup ? _pickup : _destination;
    final place = TaxiPlace(old.text, point: point, city: city);
    if (stop == TaxiStop.pickup) {
      _pickup = place;
      _pickupHere = here;
    } else {
      _destination = place;
    }
    // After the pickup is set, the next tap sets the destination.
    _target = TaxiStop.destination;
    notifyListeners();

    final address =
        await _transfers.addressOf(point.latitude, point.longitude) ??
            city ??
            '${point.latitude.toStringAsFixed(5)}, '
                '${point.longitude.toStringAsFixed(5)}';
    // The stops may have been swapped or replaced in the meantime.
    if (identical(_pickup, place)) {
      _pickup = place.named(address);
    } else if (identical(_destination, place)) {
      _destination = place.named(address);
    }
    notifyListeners();
  }

  void setPickupTime(DateTime time) {
    _pickupTime = time;
    notifyListeners();
  }

  void setPassengers(int passengers) {
    _passengers = passengers;
    notifyListeners();
  }
}

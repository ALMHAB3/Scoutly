import '../../../core/mvvm/view_model.dart';
import '../../../core/services/current_location_service.dart';
import '../../../core/services/location_watch.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';
import '../../../models/libyan_cities.dart';
import '../data/car_text_search.dart';
import '../data/cars_repository.dart';
import 'car_groups.dart';

/// What the list of cars has to show.
enum CarsStage {
  /// The phone is finding the customer.
  locating,
  loading,

  /// Neither the customer's city nor a searched one is known.
  noPlace,
  failed,

  /// The typed text finds no car, but the cities it could mean are offered.
  cityTyped,
  noMatch,
  emptyCity,
  filteredOut,
  cars,
}

/// The cars of the city the customer is in or searched for.
class CarsViewModel extends ViewModel {
  CarsViewModel({CarsRepository cars = const CarsRepository()})
      : _repository = cars;

  final CarsRepository _repository;
  late final _location = LocationWatch(_repository.canLocate);

  /// Where the customer is, once found.
  CarPlace? _home;

  /// The place whose cars are shown.
  CarPlace? _place;

  /// Whether the shown city was picked in the search field.
  bool _picked = false;
  bool _locating = false;
  bool _loading = false;
  bool _failed = false;
  List<CarModel> _all = const [];
  int _readings = 0;

  CarSearchParams get params => _params;
  CarSearchParams _params = CarSearchParams.initial();

  CarFilters get filters => _filters;
  CarFilters _filters = const CarFilters();

  /// Why the phone does not tell where it is.
  CurrentLocationError? get locationError => _locationError;
  CurrentLocationError? _locationError;

  /// The customer was found, but near none of the cities with cars.
  bool get isFarFromCities => _farAway;
  bool _farAway = false;

  String? get city => _place?.city;

  /// Whether the shown city is the one the customer is in.
  bool get isHome => _home != null && _place?.city == _home?.city;

  /// The typed name of a car, a rental company or a city.
  String get query => _query.trim();
  String _query = '';

  /// The cities the typed text could mean.
  List<LibyanCity> get cities => libyanCitiesMatching(_query);

  bool get isFiltered => _filters.isNarrow;

  List<CarModel> get _found => query.isEmpty
      ? _all
      : [
          for (final car in _all)
            if (carMatchesText(car, _query)) car,
        ];

  /// The cars that the search and the filters leave.
  List<CarModel> get cars => [
        for (final car in _found)
          if (_filters.matches(car)) car,
      ];

  List<CarGroup> get groups => groupedCars(cars);

  /// The cars the filters page counts. A half-typed city finds no car; then
  /// they are all cars of the shown city.
  List<CarModel> get carsToFilter {
    final found = _found;
    return found.isEmpty ? _all : found;
  }

  CarsStage get stage {
    if (_loading || _locating && _place == null) {
      return _locating ? CarsStage.locating : CarsStage.loading;
    }
    if (_place == null) return CarsStage.noPlace;
    if (_failed) return CarsStage.failed;
    if (cars.isNotEmpty) return CarsStage.cars;
    if (query.isNotEmpty) {
      return cities.isEmpty ? CarsStage.noMatch : CarsStage.cityTyped;
    }
    return _all.isEmpty ? CarsStage.emptyCity : CarsStage.filteredOut;
  }

  /// Finds the city the customer is in and shows its cars.
  Future<void> locate() async {
    _locating = true;
    _locationError = null;
    _farAway = false;
    notifyListeners();
    CarPlace? home;
    try {
      home = await _location.locate(_repository.customerPlace);
      _farAway = home == null;
    } on CurrentLocationException catch (error) {
      _locationError = error.reason;
    } finally {
      _locating = false;
      notifyListeners();
    }
    if (home == null) return;
    _home = home;
    // A city picked in the meantime stays.
    if (!_picked) await _show(home);
  }

  /// Shows the cars once the customer has turned the location on.
  Future<void> lookAgain() async {
    if (_locating || !await _location.turnedOn()) return;
    await locate();
  }

  Future<void> reload() async {
    final place = _place;
    if (place != null) await _show(place);
  }

  /// Reads the cars of the shown city again after a pull, or looks for the
  /// customer while no place is known. The present cars stay until the answer,
  /// and also without one; false when there was none.
  Future<bool> refresh() async {
    if (_loading || _locating) return true;
    final place = _place;
    if (place == null) {
      await locate();
      return true;
    }
    final reading = ++_readings;
    try {
      final cars = await _repository.near(place);
      if (reading != _readings) return true;
      _all = cars;
    } catch (_) {
      return reading != _readings;
    }
    _failed = false;
    notifyListeners();
    return true;
  }

  /// Reads the cars of [place]. A slower answer for a place the customer has
  /// since left is dropped.
  Future<void> _show(CarPlace place) async {
    final reading = ++_readings;
    _place = place;
    _all = const [];
    _params = _params.copyWith(city: place.city);
    _loading = true;
    _failed = false;
    notifyListeners();
    try {
      final cars = await _repository.near(place);
      if (reading != _readings) return;
      _all = cars;
    } catch (_) {
      if (reading != _readings) return;
      _failed = true;
    }
    _loading = false;
    notifyListeners();
  }

  void search(String text) {
    _query = text;
    notifyListeners();
  }

  /// The city a submitted [text] means. Null when it finds cars.
  String? cityFor(String text) =>
      _found.isEmpty ? libyanCitiesMatching(text).firstOrNull?.name : null;

  /// Shows the cars of a city the customer searched for.
  Future<void> pickCity(String city) async {
    _query = '';
    _picked = true;
    notifyListeners();
    if (_place?.city == city && !_failed) return;
    await _show(CarPlace(
      city: city,
      latitude: _home?.latitude,
      longitude: _home?.longitude,
    ));
  }

  /// Forgets the search and returns to the customer's own city.
  Future<void> clearSearch() async {
    _query = '';
    final picked = _picked;
    _picked = false;
    final home = _home;
    if (picked && home == null) {
      _readings++;
      _place = null;
      _all = const [];
      _loading = false;
      _failed = false;
    }
    notifyListeners();
    if (picked && home != null && _place?.city != home.city) await _show(home);
  }

  void setCarType(String type) {
    _filters = _filters.withType(type);
    notifyListeners();
  }

  /// Takes over the dates and filters chosen on the filters page.
  void apply(CarFilterChoice choice) {
    _params = choice.params;
    _filters = choice.filters;
    notifyListeners();
  }

  void clearFilters() {
    _filters = const CarFilters();
    notifyListeners();
  }
}

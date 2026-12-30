import '../../../core/mvvm/view_model.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';

/// The filters page: dates, type, price and features, with the number of
/// [cars] that match.
class CarFiltersViewModel extends ViewModel {
  CarFiltersViewModel({
    required CarSearchParams params,
    required CarFilters filters,
    required this.cars,
  })  : _params = params,
        _type = filters.carType,
        _minPrice = filters.minPricePerDay,
        _maxPrice = filters.maxPricePerDay,
        _features = {...filters.features};

  final List<CarModel> cars;
  String _type;
  double? _minPrice;
  double? _maxPrice;
  final Set<CarFeature> _features;

  CarSearchParams get params => _params;
  CarSearchParams _params;

  CarFilters get filters => CarFilters(
        carType: _type,
        minPricePerDay: _minPrice,
        maxPricePerDay: _maxPrice,
        features: {..._features},
      );

  int get matches => cars.where(filters.matches).length;

  /// The daily prices of the cars, in whole dollars around them.
  double get lowest => cars.isEmpty
      ? 0
      : cars
          .map((car) => car.pricePerDay)
          .reduce((a, b) => a < b ? a : b)
          .floorToDouble();
  double get highest => cars.isEmpty
      ? 0
      : cars
          .map((car) => car.pricePerDay)
          .reduce((a, b) => a > b ? a : b)
          .ceilToDouble();

  /// The chosen daily prices.
  double get from => (_minPrice ?? lowest).clamp(lowest, highest);
  double get to => (_maxPrice ?? highest).clamp(lowest, highest);

  /// A price at the end of the range is no limit.
  void setPrices(double from, double to) {
    _minPrice = from <= lowest ? null : from;
    _maxPrice = to >= highest ? null : to;
    notifyListeners();
  }

  void setCarType(String type) {
    _type = type;
    notifyListeners();
  }

  void toggleFeature(CarFeature feature) {
    if (!_features.remove(feature)) _features.add(feature);
    notifyListeners();
  }

  void setPickup(DateTime pickup) {
    _params = _params.withPickup(pickup);
    notifyListeners();
  }

  /// False when [back] is not after the pickup; the old date stays.
  bool setReturn(DateTime back) {
    final params = _params.withReturn(back);
    if (params == null) return false;
    _params = params;
    notifyListeners();
    return true;
  }

  /// Forgets everything but the dates.
  void reset() {
    _type = 'all';
    _features.clear();
    _minPrice = null;
    _maxPrice = null;
    notifyListeners();
  }
}

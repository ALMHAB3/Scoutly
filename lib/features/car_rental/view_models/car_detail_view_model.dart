import '../../../core/mvvm/view_model.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';
import '../../../models/favorite_place.dart';
import '../../favorites/data/favorites_store.dart';
import '../data/cars_repository.dart';

/// One car, and whether the customer saved it.
class CarDetailViewModel extends ViewModel {
  CarDetailViewModel(this.choice,
      {CarsRepository cars = const CarsRepository()})
      : _cars = cars {
    follow(_favorites);
  }

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final CarChoice choice;
  final CarsRepository _cars;

  CarModel get car => _car;
  late CarModel _car = choice.car;

  /// The last answer of the server did not list the car any more.
  bool _gone = false;

  String get _savedId => 'car:${car.id}';

  bool get isSoldOut => _gone || car.availableVehicles < 1;

  /// Reads the car again after a pull, among those of its city that can be
  /// rented. False without an answer.
  Future<bool> refresh() async {
    final List<CarModel> present;
    try {
      present = await _cars.near(
          CarPlace(city: car.city.isEmpty ? car.pickupLocation : car.city));
    } catch (_) {
      return false;
    }
    final now = present.where((other) => other.id == car.id).firstOrNull;
    _gone = now == null;
    if (now != null) {
      final distance = car.distanceMeters;
      _car = distance == null ? now : now.withDistanceMeters(distance);
    }
    notifyListeners();
    return true;
  }

  /// The features worth a picture that the car has.
  List<CarFeature> get features => [
        for (final feature in CarFeature.values)
          if (carHasFeature(car, feature)) feature,
      ];

  bool get isSaved => _favorites.isFavorite(_savedId);

  /// Saves the car or removes it; tells whether it is saved now.
  Future<bool> toggleSaved() async {
    final save = !isSaved;
    await _favorites.toggle(FavoritePlace(
      id: _savedId,
      title: '${car.brand} ${car.model}'.trim(),
      subtitle: car.pickupLocation,
      type: 'car',
      imageUrl: car.imageUrl,
      latitude: car.latitude,
      longitude: car.longitude,
    ));
    return save;
  }
}

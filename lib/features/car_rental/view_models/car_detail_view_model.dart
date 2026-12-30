import '../../../core/mvvm/view_model.dart';
import '../../../models/car_model.dart';
import '../../../models/car_search.dart';
import '../../../models/favorite_place.dart';
import '../../favorites/data/favorites_store.dart';

/// One car, and whether the customer saved it.
class CarDetailViewModel extends ViewModel {
  CarDetailViewModel(this.choice) {
    follow(_favorites);
  }

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final CarChoice choice;

  CarModel get car => choice.car;
  String get _savedId => 'car:${car.id}';

  bool get isSoldOut => car.availableVehicles < 1;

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

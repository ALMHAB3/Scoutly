import '../../../core/mvvm/view_model.dart';
import '../../../models/favorite_place.dart';
import '../../../models/hotel_model.dart';
import '../../../models/hotel_search.dart';
import '../../../models/review_model.dart';
import '../../favorites/data/favorites_store.dart';
import '../data/hotels_repository.dart';

/// One hotel, its reviews, and whether the customer saved it.
class HotelDetailViewModel extends ViewModel {
  HotelDetailViewModel(this.choice,
      {HotelsRepository hotels = const HotelsRepository()})
      : _hotels = hotels {
    follow(_favorites);
  }

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final HotelChoice choice;
  final HotelsRepository _hotels;

  HotelModel get hotel => choice.hotel;
  String get _savedId => 'hotel:${hotel.id}';

  bool get isSoldOut => isHotelSoldOut(hotel, choice.params.rooms);
  bool get canBook => !isSoldOut && (hotel.comparisonNightlyPrice ?? 0) > 0;

  /// Null when they could not be read.
  List<ReviewModel>? get reviews => _reviews;
  List<ReviewModel>? _reviews;

  bool get isReadingReviews => _reading;
  bool _reading = true;

  Future<void> loadReviews() async {
    _reading = true;
    notifyListeners();
    _reviews = (await _hotels.reviews(hotel.id)).data;
    _reading = false;
    notifyListeners();
  }

  /// Reads the reviews again after a pull; the present ones stay without an
  /// answer. False when there was none.
  Future<bool> refresh() async {
    final reviews = (await _hotels.reviews(hotel.id)).data;
    _reviews = reviews ?? _reviews;
    notifyListeners();
    return reviews != null;
  }

  bool get isSaved => _favorites.isFavorite(_savedId);

  /// Saves the hotel or removes it; tells whether it is saved now.
  Future<bool> toggleSaved() async {
    final save = !isSaved;
    await _favorites.toggle(FavoritePlace(
      id: _savedId,
      title: hotel.name,
      subtitle: hotel.address.isEmpty ? hotel.city : hotel.address,
      type: 'hotel',
      imageUrl: hotel.imageUrl,
      latitude: hotel.latitude,
      longitude: hotel.longitude,
    ));
    return save;
  }
}

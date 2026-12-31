import '../../../core/mvvm/view_model.dart';
import '../../../models/favorite_place.dart';
import '../data/favorites_store.dart';

/// The places the customer saved, wherever in the app they were saved.
class FavoritesViewModel extends ViewModel {
  FavoritesViewModel() {
    follow(_favorites);
  }

  final _favorites = FavoritesStore.instance;

  List<FavoritePlace> get places => _favorites.all;

  /// Reads the saved places again after a pull. False without an answer.
  Future<bool> refresh() => _favorites.refresh();

  Future<void> remove(FavoritePlace place) => _favorites.remove(place.id);
}

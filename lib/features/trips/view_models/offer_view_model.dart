import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/favorite_place.dart';
import '../../../models/travel_package_model.dart';
import '../../favorites/data/favorites_store.dart';
import '../../home/data/home_repository.dart';
import '../data/trips_repository.dart';

/// One offer of the administrator.
class OfferViewModel extends ViewModel {
  OfferViewModel(this._package,
      {TripsRepository trips = const TripsRepository(),
      HomeRepository home = const HomeRepository()})
      : _trips = trips,
        _home = home {
    follow(_favorites);
  }

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final TripsRepository _trips;
  final HomeRepository _home;

  TravelPackage get package => _package;
  TravelPackage _package;

  /// Reads the offer again after a pull. False when it was not among the
  /// answers.
  Future<bool> refresh() async {
    final now = (await _home.offers())
        .data
        ?.where((other) => other.id == package.id)
        .firstOrNull;
    if (now == null) return false;
    _package = now;
    notifyListeners();
    return true;
  }

  /// An offer is requested with an account only.
  bool get isSignedIn => _trips.isSignedIn;

  bool get isFavorite => _favorites.isFavorite(package.id);

  /// The saved place keeps its name in the [language] of the app.
  void toggleFavorite({required String language}) =>
      unawaited(_favorites.toggle(FavoritePlace(
        id: package.id,
        title: package.displayTitle(language),
        subtitle: package.displayLocation(language),
        type: 'destination',
      )));
}

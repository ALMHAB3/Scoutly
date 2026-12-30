import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/favorite_place.dart';
import '../../../models/travel_package_model.dart';
import '../../favorites/data/favorites_store.dart';
import '../data/trips_repository.dart';

/// One offer of the administrator.
class OfferViewModel extends ViewModel {
  OfferViewModel(this.package,
      {TripsRepository trips = const TripsRepository()})
      : _trips = trips {
    follow(_favorites);
  }

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final TravelPackage package;
  final TripsRepository _trips;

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

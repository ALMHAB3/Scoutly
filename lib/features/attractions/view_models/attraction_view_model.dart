import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../models/attraction_model.dart';
import '../../../models/booking_model.dart';
import '../../../models/favorite_place.dart';
import '../../../models/map_search_result.dart';
import '../../favorites/data/favorites_store.dart';
import '../data/attractions_repository.dart';

/// One landmark: saving it, finding it on the map and booking a ticket.
class AttractionViewModel extends ViewModel {
  AttractionViewModel(
    this.attraction, {
    AttractionsRepository places = const AttractionsRepository(),
    BookingDesk desk = const BookingDesk(),
    DateTime Function() now = DateTime.now,
  })  : _places = places,
        _desk = desk,
        _now = now {
    follow(_favorites);
  }

  static FavoritesStore get _favorites => FavoritesStore.instance;

  final AttractionModel attraction;
  final AttractionsRepository _places;
  final BookingDesk _desk;
  final DateTime Function() _now;

  bool get isBooking => _booking;
  bool _booking = false;

  bool get isFavorite => _favorites.isFavorite(attraction.id);

  /// Counts one visit of our own places a day, for the most visited ones.
  Future<void> recordVisit() async {
    if (attraction.isExternal) return;
    try {
      await _places.recordVisit(attraction.id);
    } catch (error) {
      debugPrint('Could not record place visit: $error');
    }
  }

  /// The saved place keeps its name in the [language] of the app.
  void toggleFavorite({required String language}) =>
      unawaited(_favorites.toggle(FavoritePlace(
        id: attraction.id,
        title: attraction.displayName(language),
        subtitle: attraction.displayCity(language),
        type:
            attraction.category == 'restaurant' || attraction.category == 'cafe'
                ? attraction.category
                : 'attraction',
        latitude: attraction.latitude,
        longitude: attraction.longitude,
      )));

  /// The landmark as the map shows it. Null when its position is not known.
  MapSearchResult? onMap({required String language}) {
    final (latitude, longitude) = (attraction.latitude, attraction.longitude);
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude == 0 && longitude == 0) {
      return null;
    }
    return MapSearchResult(
      title: attraction.displayName(language),
      address: attraction.displayLocation(language),
      category: 'attraction',
      rating: attraction.rating > 0 ? attraction.rating : null,
      latitude: latitude,
      longitude: longitude,
      thumbnail: attraction.imageUrl,
    );
  }

  /// Books a ticket for tomorrow. Null while a ticket is being booked.
  Future<BookingResult?> book({
    required String language,
    required String confirmedTitle,
    required Checkout checkout,
  }) async {
    if (_booking) return null;
    _booking = true;
    notifyListeners();
    try {
      final today = _now();
      final fee = attraction.entryFee;
      return await _desk.book(
        BookingModel(
          id: today.millisecondsSinceEpoch.toString(),
          type: BookingType.attraction,
          title: attraction.displayName(language),
          subtitle: attraction.displayCity(language),
          date: DateTime(today.year, today.month, today.day + 1),
          endDate: DateTime(today.year, today.month, today.day + 2),
          price: fee,
          refCode: newBookingReference('A'),
          imageUrl: attraction.imageUrl,
          partnerListingId: attraction.partnerListingId,
        ),
        // Without an entry fee there is nothing to pay.
        charge: fee != null && fee > 0 ? (amount: fee, currency: 'USD') : null,
        checkout: checkout,
        confirmedTitle: confirmedTitle,
      );
    } finally {
      _booking = false;
      notifyListeners();
    }
  }
}

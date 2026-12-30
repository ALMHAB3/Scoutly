import '../../../core/mvvm/view_model.dart';
import '../../../models/legacy_attraction_review_model.dart';

/// Decides what becomes of each listing of an old attraction partner.
class LegacyReviewViewModel extends ViewModel {
  LegacyReviewViewModel(this.partner);

  static const omit = 'omit';
  static const create = 'create';
  static const _existing = 'existing:';

  /// Joins the listing with a place of the catalog.
  static String existing(String placeId) => '$_existing$placeId';

  final LegacyAttractionPartner partner;
  final _choices = <int, String>{};

  String choice(int listingId) => _choices[listingId] ?? omit;

  void choose(int listingId, String choice) {
    _choices[listingId] = choice;
    notifyListeners();
  }

  /// As the server expects them.
  List<Map<String, dynamic>> get decisions => [
        for (final listing in partner.listings)
          if (listing.canMapToPlace) _decision(listing.id),
      ];

  Map<String, dynamic> _decision(int listingId) {
    final choice = this.choice(listingId);
    return choice.startsWith(_existing)
        ? {
            'listing_id': listingId,
            'action': 'existing',
            'monument_id': choice.substring(_existing.length),
          }
        : {'listing_id': listingId, 'action': choice};
  }
}

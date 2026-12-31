import 'package:geolocator/geolocator.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/attractions/data/attraction_search.dart';
import 'package:scoutly/features/attractions/data/attractions_repository.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/attraction_place_suggestion.dart';
import 'package:scoutly/models/attraction_search_page.dart';

AttractionModel landmark(String id, {String category = 'historical'}) =>
    AttractionModel(
      id: id,
      name: id,
      city: 'Tripoli',
      country: 'Libya',
      description: '',
      category: category,
      rating: 0,
      reviewCount: 0,
      latitude: 32.8,
      longitude: 13.2,
      tags: const [],
    );

AttractionPlaceSuggestion suggestion(
  String label, {
  String type = 'city',
  String? city,
  String countryCode = 'ly',
}) =>
    AttractionPlaceSuggestion(
      label: label,
      city: city ?? label,
      country: 'Libya',
      countryCode: countryCode,
      resultType: type,
    );

AttractionSearchPage page(List<AttractionModel> landmarks,
        {bool hasMore = false}) =>
    AttractionSearchPage(
        attractions: landmarks, totalCount: landmarks.length, hasMore: hasMore);

CurrentPlace placeIn(String? city) => CurrentPlace(
      position: Position(
        latitude: 32.3,
        longitude: 15,
        timestamp: DateTime(2027),
        accuracy: 1,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
      city: city,
      country: city == null ? null : 'Libya',
    );

typedef AttractionSearchRequest = ({
  AttractionSearch search,
  String? category,
  int offset
});

class FakeAttractionsRepository implements AttractionsRepository {
  final requests = <AttractionSearchRequest>[];
  final asked = <String>[];
  final calls = <String>[];
  int featuredReads = 0;
  int placeReads = 0;

  Future<AttractionSearchPage> Function(AttractionSearchRequest request)
      onSearch = (_) async => page(const []);
  Future<List<AttractionPlaceSuggestion>> Function(String query) onSuggest =
      (_) async => const [];

  /// Null means the server refuses.
  List<AttractionModel>? storedFeatured = [];

  /// Null means the phone does not tell where it is.
  CurrentPlace? here;
  AttractionSearch? last;
  AttractionSearch? remembered;

  @override
  Future<AttractionSearchPage> search(AttractionSearch search,
      {String? category, required int offset, required int limit}) {
    final request = (search: search, category: category, offset: offset);
    requests.add(request);
    return onSearch(request);
  }

  @override
  Future<List<AttractionPlaceSuggestion>> suggestions(String query,
      {required String language, double? latitude, double? longitude}) {
    asked.add(query);
    return onSuggest(query);
  }

  @override
  Future<List<AttractionModel>> featured() async {
    featuredReads++;
    return storedFeatured ?? (throw Exception('no connection'));
  }

  @override
  Future<bool> canLocate() async => here != null;

  @override
  Future<CurrentPlace> currentPlace() async {
    placeReads++;
    return here ??
        (throw const CurrentLocationException(
            CurrentLocationError.permissionDenied));
  }

  @override
  Future<AttractionSearch?> lastSearch({required String language}) async =>
      last;

  @override
  void remember(AttractionSearch search) => remembered = search;

  @override
  void cancel() => calls.add('cancel');

  @override
  Future<void> recordVisit(String id) async => calls.add('visit $id');
}

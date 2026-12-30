import '../../models/attraction_model.dart';
import '../../models/attraction_search_page.dart';
import '../api/api_client.dart';

/// Landmarks that more than one page shows.
class LandmarksRepository {
  const LandmarksRepository();

  /// From all Libyan cities, mixed anew each time. Throws without a
  /// connection.
  Future<List<AttractionModel>> featured({required int limit}) async {
    final answer = await ApiClient.instance.http.get(
      '/attractions/featured',
      queryParameters: {'limit': limit},
    );
    return landmarkPageOf(answer.data).attractions;
  }
}

/// The landmarks in an answer of the server, without other kinds of places.
AttractionSearchPage landmarkPageOf(Object? answer) {
  if (answer is! Map || answer['attractions'] is! List) {
    throw const FormatException('Unexpected landmarks answer');
  }
  final page = AttractionSearchPage.fromJson(Map<String, dynamic>.from(answer));
  return AttractionSearchPage(
    attractions: page.attractions.where((place) => place.isLandmark).toList(),
    totalCount: page.totalCount,
    hasMore: page.hasMore,
    warnings: page.warnings,
  );
}

import '../../models/flight_model.dart';
import '../api/api_client.dart';

/// Airports as the server knows them.
class AirportsRepository {
  const AirportsRepository();

  /// By code, name or city; the usual ones for an empty [query]. Throws
  /// without a connection.
  Future<AirportSearchResult> find(String query) async {
    final answer = await ApiClient.instance.http.get(
      '/airports/search',
      queryParameters: {'query': query.trim()},
    );
    return AirportSearchResult.fromJson(
        Map<String, dynamic>.from(answer.data as Map));
  }
}

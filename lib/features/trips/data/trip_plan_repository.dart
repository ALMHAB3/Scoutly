import '../../../core/api/api_client.dart';
import '../../../core/services/api_result.dart';
import '../../../core/utils/iso_day.dart';
import '../../../models/travel_preferences.dart';
import '../../profile/data/profile_repository.dart';

/// Plans that the server makes for the days of a trip. They are not stored.
class TripPlanRepository {
  const TripPlanRepository();

  Future<ApiResult<TravelPreferences>> savedPreferences() =>
      const ProfileRepository().travelPreferences();

  /// The server's plan as it is; ItineraryPlan reads it. It can be without
  /// stops, and then its warnings say why. Without interests in the
  /// [preferences] any kind of place fits.
  Future<ApiResult<Map<String, dynamic>>> plan({
    required String city,
    required int days,
    required TravelPreferences preferences,
    DateTime? startDate,
  }) =>
      ApiClient.instance.request((http) async {
        final answer = await http.post('/itineraries/plan', data: {
          'city': city,
          'days': days,
          'interests': preferences.interests,
          'budget': preferences.budgetLevel,
          'pace': preferences.travelPace,
          if (startDate != null) 'start_date': isoDay(startDate),
        });
        return Map<String, dynamic>.from(answer.data as Map);
      });
}

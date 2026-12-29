import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/travel_preferences.dart';

/// Plans that the server makes for the days of a trip. They are not stored.
class TripPlanRepository {
  const TripPlanRepository();

  Future<ApiResult<TravelPreferences>> savedPreferences() =>
      ApiService.instance.getTravelPreferences();

  /// ItineraryPlan reads the answer.
  Future<ApiResult<Map<String, dynamic>>> plan({
    required String city,
    required int days,
    required TravelPreferences preferences,
    DateTime? startDate,
  }) =>
      ApiService.instance.planItinerary(
        city: city,
        days: days,
        interests: preferences.interests,
        budget: preferences.budgetLevel,
        pace: preferences.travelPace,
        startDate: startDate,
      );
}

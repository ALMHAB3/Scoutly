import '../../../core/constants/libyan_cities.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/itinerary_plan.dart';
import '../../../models/travel_preferences.dart';
import '../data/saved_plans_store.dart';
import '../data/trip_plan_repository.dart';

/// Asks the server for a plan of the days of a trip.
class PlanTripViewModel extends ViewModel {
  PlanTripViewModel({
    TripPlanRepository plans = const TripPlanRepository(),
    SavedPlansStore? saved,
  })  : _plans = plans,
        _saved = saved ?? SavedPlansStore.instance {
    follow(_saved);
  }

  static const maxDays = 7;

  final TripPlanRepository _plans;
  final SavedPlansStore _saved;
  Map<String, dynamic>? _answer;

  bool get isLoading => _loading;
  bool _loading = true;

  bool get isPlanning => _planning;
  bool _planning = false;

  /// English name of a Libyan city.
  String? get city => _city;
  String? _city;
  set city(String? city) => _change(() => _city = city);

  int? get days => _days;
  int? _days;
  set days(int? days) => _change(() => _days = days);

  DateTime? get startDate => _startDate;
  DateTime? _startDate;
  set startDate(DateTime? date) => _change(() => _startDate = date);

  TravelPreferences get preferences => _preferences;
  TravelPreferences _preferences = const TravelPreferences();
  set preferences(TravelPreferences preferences) =>
      _change(() => _preferences = preferences);

  /// The server needs these two.
  bool get isComplete => _city != null && _days != null;

  bool get hasAnswer => _answer != null;

  /// Null when the server found nothing to plan; [warnings] say why.
  ItineraryPlan? get itinerary => _itinerary;
  ItineraryPlan? _itinerary;

  /// The plan on screen is kept on the device, and was not deleted since.
  bool get isSaved => _saved.all.any((plan) => plan.id == _savedId);
  String? _savedId;

  bool get isSaving => _saving;
  bool _saving = false;

  List<String> warnings(String language) =>
      ItineraryPlan.warningsOf(_answer ?? const {}, language);

  /// A plan on screen always belongs to the choices above it.
  void _change(void Function() change) {
    change();
    _show(null);
    notifyListeners();
  }

  void _show(Map<String, dynamic>? answer) {
    _answer = answer;
    _savedId = null;
    _itinerary = ItineraryPlan.tryParse(answer);
  }

  /// The saved preferences only fill the form in, so it opens without them.
  Future<void> load() async {
    final saved = (await _plans.savedPreferences()).data;
    _loading = false;
    if (saved != null) {
      _preferences = saved;
      final wanted = saved.preferredDestination.trim().toLowerCase();
      for (final city in libyanCities) {
        if (city.name.toLowerCase() == wanted || city.nameAr == wanted) {
          _city = city.name;
        }
      }
    }
    notifyListeners();
  }

  /// Whether the plan is kept now.
  Future<bool> save() async {
    final plan = _itinerary;
    if (plan == null || isSaved || _saving) return isSaved;
    _saving = true;
    notifyListeners();
    String? id;
    try {
      id = await _saved.save(plan);
    } on Exception {
      // Told by the answer.
    }
    _saving = false;
    // Another plan may be on screen by now.
    if (identical(plan, _itinerary)) _savedId = id;
    notifyListeners();
    return id != null;
  }

  /// Null when nothing was sent.
  Future<ApiResult<void>?> plan() async {
    final city = _city;
    final days = _days;
    if (city == null || days == null || _planning) return null;
    _planning = true;
    _show(null);
    notifyListeners();
    final result = await _plans.plan(
      city: city,
      days: days,
      preferences: _preferences,
      startDate: _startDate,
    );
    _planning = false;
    _show(result.data);
    notifyListeners();
    return result;
  }
}

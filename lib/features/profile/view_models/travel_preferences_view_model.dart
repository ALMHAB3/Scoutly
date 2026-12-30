import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/travel_preferences.dart';
import '../data/profile_repository.dart';

class TravelPreferencesViewModel extends ViewModel {
  TravelPreferencesViewModel(
      {ProfileRepository profile = const ProfileRepository()})
      : _profile = profile;

  final ProfileRepository _profile;

  TravelPreferences get preferences => _preferences;
  TravelPreferences _preferences = const TravelPreferences();
  set preferences(TravelPreferences preferences) {
    _preferences = preferences;
    notifyListeners();
  }

  bool get isLoading => _loading;
  bool _loading = true;

  bool get loadFailed => _loadFailed;
  bool _loadFailed = false;

  bool get isSaving => _saving;
  bool _saving = false;

  /// True once the stored preferences were read.
  Future<bool> load() async {
    if (!_loading) {
      _loading = true;
      notifyListeners();
    }
    final result = await _profile.travelPreferences();
    _loading = false;
    _loadFailed = result.data == null;
    _preferences = result.data ?? _preferences;
    notifyListeners();
    return !_loadFailed;
  }

  /// Null when a saving is still running.
  Future<ApiResult<void>?> save({required String destination}) async {
    if (_saving) return null;
    _saving = true;
    notifyListeners();
    final result = await _profile.saveTravelPreferences(
        _preferences.copyWith(preferredDestination: destination.trim()));
    _saving = false;
    _preferences = result.data ?? _preferences;
    notifyListeners();
    return result;
  }
}

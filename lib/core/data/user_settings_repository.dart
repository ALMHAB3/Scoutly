import '../api/api_client.dart';
import '../services/api_result.dart';

/// The settings that follow an account to its other devices.
class UserSettingsRepository {
  const UserSettingsRepository();

  /// Empty when the account has none yet.
  Future<ApiResult<Map<String, dynamic>>> read() =>
      ApiClient.instance.request((http) async {
        final data = (await http.get('/settings')).data;
        final settings = data is Map ? data['settings'] : null;
        return settings is Map
            ? Map<String, dynamic>.from(settings)
            : <String, dynamic>{};
      });

  Future<ApiResult<void>> save(Map<String, Object> changes) =>
      ApiClient.instance.send((http) => http.put('/settings', data: changes));
}

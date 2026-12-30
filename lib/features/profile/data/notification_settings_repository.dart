import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/user_settings_sync.dart';
import '../../../models/notification_setting.dart';

/// Which notifications the customer wants, on the device and on the server.
class NotificationSettingsRepository {
  const NotificationSettingsRepository();

  /// Only what the customer chose.
  Future<Map<NotificationSetting, bool>> read() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final setting in NotificationSetting.values)
        if (prefs.getBool(setting.key) case final on?) setting: on,
    };
  }

  Future<void> save(NotificationSetting setting, bool on) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(setting.key, on);
    await UserSettingsSync.instance.push({setting.key: on});
  }
}

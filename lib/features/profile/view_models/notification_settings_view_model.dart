import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/notification_setting.dart';
import '../data/notification_settings_repository.dart';

class NotificationSettingsViewModel extends ViewModel {
  NotificationSettingsViewModel(
      {NotificationSettingsRepository settings =
          const NotificationSettingsRepository()})
      : _settings = settings;

  final NotificationSettingsRepository _settings;
  final _chosen = <NotificationSetting, bool>{};

  bool isOn(NotificationSetting setting) => _chosen[setting] ?? setting.usually;

  Future<void> load() async {
    _chosen.addAll(await _settings.read());
    notifyListeners();
  }

  void turn(NotificationSetting setting, bool on) {
    _chosen[setting] = on;
    notifyListeners();
    unawaited(_settings.save(setting, on));
  }
}

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../global_widgets/locale_controller.dart';
import '../api/session.dart';
import '../data/user_settings_repository.dart';
import 'currency_service.dart';

/// Keeps a signed-in customer's app settings (notification toggles,
/// language, currency) in the database so they follow the account to other
/// devices. The device copy in SharedPreferences stays as the
/// offline cache and is what the app reads at startup.
class UserSettingsSync {
  static final UserSettingsSync instance = UserSettingsSync._();
  UserSettingsSync._();

  static const _server = UserSettingsRepository();

  static const notificationKeys = [
    'notif_trip',
    'notif_promo',
    'notif_zen',
    'notif_general',
  ];

  bool _applying = false;

  /// Chosen while nobody was signed in. It wins over what the account had.
  final _chosenSignedOut = <String, Object>{};

  /// Sends changed settings to the server. Failures are logged only; the
  /// setting is already saved on the device.
  Future<void> push(Map<String, Object> changes) async {
    if (_applying || changes.isEmpty) return;
    if (Session.instance.user == null) _chosenSignedOut.addAll(changes);
    if (!Session.instance.savesOnServer) return;
    final result = await _server.save(changes);
    if (result.isFailure) {
      debugPrint(
          'Settings were kept on this device only: ${result.errorMessage}');
    }
  }

  /// Loads the account's saved settings and applies them on this device.
  /// The first time an account syncs and has nothing stored yet, the
  /// current device settings are uploaded instead.
  Future<void> pullAndApply() async {
    if (!Session.instance.savesOnServer) return;
    final result = await _server.read();
    if (!result.isSuccess || result.data == null) return;
    final chosen = {..._chosenSignedOut};
    _chosenSignedOut.clear();
    if (result.data!.isEmpty) {
      await push(await _currentDeviceSettings());
      return;
    }
    final settings = {...result.data!, ...chosen};
    _applying = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in notificationKeys) {
        final value = settings[key];
        if (value is bool) await prefs.setBool(key, value);
      }
      final locale = settings['locale'];
      if (locale is String && locale.isNotEmpty) {
        await LocaleController.instance.setLocale(Locale(locale));
      }
      final currency = settings['currency'];
      if (currency is String && currency.isNotEmpty) {
        try {
          await CurrencyService.instance.selectCode(currency);
        } on ArgumentError {
          debugPrint('Ignoring unsupported saved currency $currency');
        }
      }
    } finally {
      _applying = false;
    }
    await push(chosen);
  }

  Future<Map<String, Object>> _currentDeviceSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final values = <String, Object>{
      'locale': LocaleController.instance.locale.languageCode,
      'currency': CurrencyService.instance.selected.code,
    };
    for (final key in notificationKeys) {
      final value = prefs.getBool(key);
      if (value != null) values[key] = value;
    }
    return values;
  }
}

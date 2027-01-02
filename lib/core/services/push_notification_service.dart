import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../features/notifications/data/notifications_store.dart';
import '../../global_widgets/locale_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../models/notification_item.dart';
import '../api/session.dart';
import '../data/push_tokens_repository.dart';
import 'phone_messaging.dart';

/// Messages of the server on this phone, also while the app is closed. The
/// inbox of the account keeps each of them, so nothing is lost where this does
/// not work: in a browser, and in a build without Firebase.
class PushNotificationService {
  PushNotificationService(this._phone);

  static final PushNotificationService instance =
      PushNotificationService(FirebasePhoneMessaging());

  final PhoneMessaging _phone;
  static const _accounts = PushTokensRepository();

  /// The message that was tapped and whose page is not open yet. Whoever opens
  /// it sets this back to null.
  final ValueNotifier<NotificationItem?> opened = ValueNotifier(null);

  String? _address;
  String? _lastOpened;
  Future<bool>? _started;
  Future<void> _last = Future.value();

  /// Whether messages can arrive here; asks the phone once.
  Future<bool> _isOn() => _started ??= _start();

  Future<bool> _start() async {
    try {
      await LocaleController.instance.ensureLoaded();
      await _phone.start(
          channelName: lookupAppLocalizations(LocaleController.instance.locale)
              .notificationsTitle);
      return true;
    } catch (error) {
      debugPrint('No messages on this phone: $error');
      return false;
    }
  }

  /// Called once when the app starts.
  Future<void> initialize() async {
    if (!await _isOn()) return;
    _phone.newAddresses.listen(_register);
    _phone.arrivals.listen(_show);
    _phone.taps.listen(_open);
    final first = await _phone.tapThatOpenedTheApp();
    if (first != null) _open(first);
  }

  /// Partners get no messages yet.
  static bool get _getsMessages {
    final user = Session.instance.user;
    return user != null && !user.isPartner;
  }

  /// Called when an account is signed in: its messages come to this phone.
  /// Waits for the customer's answer, and not for the server.
  Future<void> syncTokenWithBackend() async {
    if (!_getsMessages || !await _isOn()) return;
    unawaited(_inTurn('The registration of the phone', () async {
      final address = await _phone.address();
      if (address != null) await _register(address);
    }));
    await _orSkip('The question about messages',
        () => _phone.askPermission().timeout(const Duration(minutes: 1)));
  }

  Future<void> _register(String address) async {
    _address = address;
    if (_getsMessages) await _accounts.add(address);
  }

  /// Called before an account signs out.
  Future<void> detachTokenFromCurrentUser() async {
    final address = _address;
    if (address != null && Session.instance.user != null) {
      await _accounts.remove(address);
    }
  }

  /// Called when no account is signed in any more. The server cannot always be
  /// told, so the address of this phone ends here too.
  Future<void> forgetPhone() async {
    opened.value = null;
    _address = null;
    if (_started == null || !await _isOn()) return;
    await _inTurn('Forgetting the phone', _phone.forgetAddress);
  }

  Future<void> _show(PhoneMessage message) async {
    unawaited(NotificationsStore.instance.refresh());
    await _orSkip('A message', () => _phone.show(message));
  }

  void _open(Map<String, dynamic> data) {
    final message = NotificationItem.fromServerJson(data);
    // Android tells twice of a tap that starts the app.
    if (message.page == null || message.id == _lastOpened) return;
    _lastOpened = message.id;
    opened.value = message;
  }

  /// One after the other: the next account must not get an address that is
  /// being forgotten. Without a connection none waits for long.
  Future<void> _inTurn(String step, Future<void> Function() run) =>
      _last = _last.then((_) =>
          _orSkip(step, () => run().timeout(const Duration(seconds: 30))));

  static Future<void> _orSkip(String step, Future<void> Function() run) async {
    try {
      await run();
    } catch (error) {
      debugPrint('$step was skipped: $error');
    }
  }
}

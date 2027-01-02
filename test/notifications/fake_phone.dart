import 'dart:async';

import 'package:scoutly/core/services/phone_messaging.dart';

/// A phone with Firebase, and what the app asked of it.
class FakePhone implements PhoneMessaging {
  /// Without google-services.json.
  bool isSetUp = true;
  String? currentAddress = 'phone-1';
  Map<String, dynamic>? openedWith;

  /// Kept open by tests where the customer or the network takes its time.
  Future<void>? answer;
  Future<void>? forgetting;

  final asked = <String>[];
  final shown = <PhoneMessage>[];
  final _newAddresses = StreamController<String>.broadcast();
  final _arrivals = StreamController<PhoneMessage>.broadcast();
  final _taps = StreamController<Map<String, dynamic>>.broadcast();

  void replaceAddress(String address) => _newAddresses.add(address);
  void receive(PhoneMessage message) => _arrivals.add(message);
  void tap(Map<String, dynamic> data) => _taps.add(data);

  @override
  Future<void> start({required String channelName}) async {
    asked.add('start');
    if (!isSetUp) throw StateError('no google-services.json');
  }

  @override
  Future<void> askPermission() async {
    asked.add('permission');
    await answer;
  }

  @override
  Future<String?> address() async {
    asked.add('address');
    return currentAddress;
  }

  @override
  Future<void> forgetAddress() async {
    asked.add('forget');
    await forgetting;
    currentAddress = 'phone-after-sign-out';
  }

  @override
  Future<Map<String, dynamic>?> tapThatOpenedTheApp() async => openedWith;
  @override
  Future<void> show(PhoneMessage message) async => shown.add(message);
  @override
  Stream<String> get newAddresses => _newAddresses.stream;
  @override
  Stream<PhoneMessage> get arrivals => _arrivals.stream;
  @override
  Stream<Map<String, dynamic>> get taps => _taps.stream;
}

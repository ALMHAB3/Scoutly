import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone as far as files go: what was put in its Downloads folder and
/// what was handed to other apps.
class FakePhone {
  FakePhone() {
    _answer('scoutly/downloads', (call) {
      if (isBroken) throw PlatformException(code: 'io');
      if (isOld) return false;
      downloads.add(_file(call));
      return true;
    });
    _answer('net.nfet.printing', (call) {
      shared.add(_file(call, bytes: 'doc'));
      return 1;
    });
  }

  /// Android 9 and earlier: no app may write to Downloads unasked.
  bool isOld = false;
  bool isBroken = false;
  final downloads = <({String name, String start})>[];
  final shared = <({String name, String start})>[];

  static ({String name, String start}) _file(MethodCall call,
          {String bytes = 'bytes'}) =>
      (
        name: call.arguments['name'] as String,
        start: String.fromCharCodes(
            (call.arguments[bytes] as Uint8List).take(5).toList()),
      );

  static void _answer(String channel, Object? Function(MethodCall) answer) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        MethodChannel(channel), (call) async => answer(call));
    addTearDown(
        () => messenger.setMockMethodCallHandler(MethodChannel(channel), null));
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/core/services/location_settings_service.dart';
import 'package:scoutly/core/services/location_watch.dart';

import 'phone_location.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PhoneLocation phone;
  setUp(() => phone = PhoneLocation.install());

  group('whether the phone would tell where it is', () {
    const location = CurrentLocationService();

    test('is known without asking the customer', () async {
      expect(await location.isAllowed(), isTrue);
      phone.permission = LocationPermission.denied;
      expect(await location.isAllowed(), isFalse);
      phone.permission = LocationPermission.deniedForever;
      expect(await location.isAllowed(), isFalse);
      phone
        ..permission = LocationPermission.always
        ..isOn = false;
      expect(await location.isAllowed(), isFalse);
      expect(phone.calls, isEmpty);
    });

    test('is no when the phone cannot say', () async {
      phone.isBroken = true;
      expect(await location.isAllowed(), isFalse);
    });
  });

  group('the settings that help', () {
    for (final (error, page) in [
      (CurrentLocationError.serviceDisabled, 'location settings'),
      (CurrentLocationError.unableToDetermine, 'location settings'),
      (CurrentLocationError.permissionDenied, 'app settings'),
      (CurrentLocationError.permissionDeniedForever, 'app settings'),
    ]) {
      test('after ${error.name} are the $page', () async {
        await LocationSettingsService.openFor(error);
        expect(phone.calls, [page]);
      });
    }
  });

  group('the location turned on', () {
    late bool allowed;
    late LocationWatch watch;
    setUp(() {
      allowed = false;
      watch = LocationWatch(() async => allowed);
    });

    Future<void> fail() => expectLater(
        watch.locate<int>(() => throw Exception('no position')),
        throwsException);

    test('is noticed after it was off', () async {
      await fail();
      expect(await watch.turnedOn(), isFalse);
      allowed = true;
      expect(await watch.turnedOn(), isTrue);
    });

    test('is no news before a page needed it', () async {
      allowed = true;
      expect(await watch.turnedOn(), isFalse);
    });

    test('is no news when the customer allowed it on the page', () async {
      expect(
          await watch.locate(() async {
            allowed = true;
            return 7;
          }),
          7);
      expect(await watch.turnedOn(), isFalse);
    });

    // The phone can ask to improve the accuracy. Looking again whenever that
    // question is declined would ask it for ever.
    test('is no news when it was on and yet not found', () async {
      allowed = true;
      await fail();
      expect(await watch.turnedOn(), isFalse);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/admin/view_models/partner_dashboard_view_model.dart';
import 'package:scoutly/features/admin/view_models/transfer_driver_view_model.dart';
import 'package:scoutly/models/partner_dashboard_model.dart';

import 'fakes.dart';

PartnerDashboardViewModel dashboard(FakePartner partner) =>
    PartnerDashboardViewModel(partner: partner, ratingDelay: Duration.zero);

void main() {
  group('the partner dashboard', () {
    test('reads the overview, and each section once', () async {
      final fake = FakePartner();
      final page = dashboard(fake);
      final first = page.load();
      expect(page.isLoading, isTrue);
      await first;
      expect(page.isLoading, isFalse);
      expect(page.overview?.companyName, 'Sara Hotels');

      for (final section in PartnerSection.values) {
        await page.select(section);
        await page.select(section);
        expect(page.section, section);
      }
      expect(
          fake.calls, ['dashboard', 'listings', 'reservations', 'customers']);
      expect(page.listings, hasLength(1));
      expect(page.reservations, hasLength(1));
      expect(page.customers, hasLength(1));
      expect(page.isLoadingSection, isFalse);
    });

    test('a section that cannot be read says so until another is opened',
        () async {
      final fake = FakePartner()..people = ApiResult.failure('down');
      final page = dashboard(fake);
      await page.load();
      await page.select(PartnerSection.customers);
      expect(page.hasFailed, isTrue);
      await page.select(PartnerSection.overview);
      expect(page.hasFailed, isFalse);
    });

    test('refreshing reads the overview and the open section', () async {
      final fake = FakePartner();
      final page = dashboard(fake);
      await page.select(PartnerSection.reservations);
      fake.calls.clear();
      await page.refresh();
      expect(fake.calls, ['dashboard', 'reservations']);

      fake
        ..calls.clear()
        ..data = ApiResult.failure('down');
      await page.refresh();
      expect(fake.calls, ['dashboard']);
      expect(page.hasFailed, isTrue);
    });

    test('a partner adds listings of its own service only', () {
      String type(String? service) => dashboard(
              FakePartner()..user = user(role: 'partner', service: service))
          .listingType;
      expect(type('airline'), 'flight');
      expect(type('hotel'), 'hotel');
      expect(type('car'), 'car');
      expect(type('transfer'), 'transfer');
      expect(type('travel'), 'package');
    });

    test('only a partner may see it', () {
      expect(dashboard(FakePartner()).isPartner, isFalse);
      expect(dashboard(FakePartner()..user = user()).isPartner, isFalse);
      final fake = FakePartner()..user = user(role: 'partner', service: 'car');
      expect(dashboard(fake).isPartner, isTrue);
    });
  });

  group('storing a listing', () {
    final rated = ApiResult.success([
      listing('hotel', attributes: {'google_rating': 4})
    ]);

    test('reads the listings and the overview again', () async {
      final fake = FakePartner()..saved = ApiResult.success(listing('car'));
      final page = dashboard(fake);
      final result = await page.save(listing('car'));
      expect(result.isSuccess, isTrue);
      await pumpEventQueue();
      expect(fake.calls, [('save', 'Listing'), 'listings', 'dashboard']);
    });

    test('waits for the rating of a hotel, which arrives later', () async {
      final fake = FakePartner()
        ..lists = [
          ApiResult.success([listing('hotel')]),
          ApiResult.success([listing('hotel')]),
          rated,
        ];
      final page = dashboard(fake);
      await page.save(listing('hotel'));
      await pumpEventQueue();
      expect(fake.calls.where((call) => call == 'listings'), hasLength(3));
      expect(page.listings.single.googleRating, 4);
    });

    test('stops asking after four times, or once it is closed', () async {
      final fake = FakePartner();
      await dashboard(fake).save(listing('hotel'));
      await pumpEventQueue();
      expect(fake.calls.where((call) => call == 'listings'), hasLength(1 + 4));

      final closed = FakePartner();
      final page = dashboard(closed);
      final saving = page.save(listing('hotel'));
      page.dispose();
      await saving;
      await pumpEventQueue();
      expect(closed.calls, [('save', 'Listing')]);
    });

    test('a refusal changes nothing', () async {
      final fake = FakePartner()
        ..saved = ApiResult.failure('no')
        ..stored = ApiResult.failure('no');
      final page = dashboard(fake);
      expect((await page.save(listing('hotel'))).errorMessage, 'no');
      expect((await page.toggle(listing('hotel'))).errorMessage, 'no');
      await pumpEventQueue();
      expect(fake.calls, [('save', 'Listing'), ('active', 7, false)]);
      expect(page.hasFailed, isFalse);
    });

    test('an active listing is paused, and read again', () async {
      final fake = FakePartner();
      await dashboard(fake).toggle(listing('hotel'));
      await pumpEventQueue();
      expect(fake.calls, [('active', 7, false), 'listings', 'dashboard']);
    });
  });

  group('the driver of a ride', () {
    PartnerReservation ride(String id, String status, [String? type]) =>
        PartnerReservation.fromJson(
            {'id': id, 'type': type ?? 'transfer', 'status': status});

    test('is chosen for rides that are not over', () {
      expect(rideWithoutEnd(ride('transfer-42', 'confirmed')), 42);
      expect(rideWithoutEnd(ride('transfer-42', 'Completed')), isNull);
      expect(rideWithoutEnd(ride('transfer-42', 'cancelled')), isNull);
      expect(rideWithoutEnd(ride('booking-42', 'confirmed')), isNull);
      expect(rideWithoutEnd(ride('transfer-42', 'confirmed', 'car')), isNull);
    });

    test('is read first', () async {
      final fake = FakePartner()
        ..assigned = ApiResult.success(
            {'driver_name': 'Ali', 'driver_phone': '0911', 'other': 1});
      final driver = TransferDriverViewModel(42, partner: fake);
      expect(driver.isLoading, isTrue);
      expect((await driver.load()).isSuccess, isTrue);
      expect(driver.isLoading, isFalse);
      expect(driver.text(DriverField.name), 'Ali');
      expect(driver.text(DriverField.plate), '');
      expect(driver.isAssigned, isTrue);
    });

    test('needs a name, a plate and a phone; the photo is a safe link', () {
      final driver = TransferDriverViewModel(42, partner: FakePartner());
      expect(driver.problem(DriverField.name), DriverProblem.missing);
      expect(driver.problem(DriverField.phone), DriverProblem.missing);
      expect(driver.problem(DriverField.plate), DriverProblem.missing);
      expect(driver.problem(DriverField.color), isNull);
      expect(driver.problem(DriverField.photo), isNull);
      driver
        ..write(DriverField.phone, 'x')
        ..write(DriverField.photo, 'http://photo');
      expect(driver.problem(DriverField.phone), DriverProblem.invalid);
      expect(driver.problem(DriverField.photo), DriverProblem.invalid);
      driver
        ..write(DriverField.phone, ' +218 (91) 234-5678 ')
        ..write(DriverField.photo, 'https://photo');
      expect(driver.problem(DriverField.phone), isNull);
      expect(driver.problem(DriverField.photo), isNull);
    });

    test('is stored once complete, and taken off with empty texts', () async {
      final fake = FakePartner();
      final driver = TransferDriverViewModel(42, partner: fake)
        ..write(DriverField.name, ' Ali ');
      expect(await driver.save(), isNull);
      expect(fake.calls, isEmpty);

      driver
        ..write(DriverField.phone, '0912345678')
        ..write(DriverField.plate, '5-1');
      final saving = driver.save();
      expect(driver.isSaving, isTrue);
      expect(await driver.save(), isNull);
      expect((await saving)?.isSuccess, isTrue);
      expect(driver.isSaving, isFalse);

      expect((await driver.remove())?.isSuccess, isTrue);
      expect(fake.calls, [
        ('assign', 42, 'Ali', '0912345678', '5-1', '', ''),
        ('assign', 42, '', '', '', '', ''),
      ]);
    });
  });
}

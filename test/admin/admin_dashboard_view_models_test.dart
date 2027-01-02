import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/admin/view_models/admin_dashboard_view_model.dart';
import 'package:scoutly/features/admin/view_models/admin_partners_view_model.dart';
import 'package:scoutly/features/admin/view_models/legacy_review_view_model.dart';
import 'package:scoutly/features/admin/view_models/lyd_rate_view_model.dart';
import 'package:scoutly/models/legacy_attraction_review_model.dart';

import 'fakes.dart';

void main() {
  group('the dashboard', () {
    test('is for administrators only', () {
      final fake = FakeDashboard();
      final dashboard = AdminDashboardViewModel(dashboard: fake);
      expect(dashboard.admin, isNull);
      fake.user = user(role: 'partner');
      expect(dashboard.admin, isNull);
      fake.user = user();
      expect(dashboard.admin?.name, 'Sara');
    });

    test('reads the overview and the waiting requests', () async {
      final dashboard = AdminDashboardViewModel(dashboard: FakeDashboard());
      final loading = dashboard.load();
      expect(dashboard.isLoading, isTrue);
      await loading;
      expect(dashboard.isLoading, isFalse);
      expect(dashboard.overview, isNotNull);
      expect(dashboard.pendingRequests, 4);
    });

    test('a count that cannot be read is left out', () async {
      final fake = FakeDashboard();
      final dashboard = AdminDashboardViewModel(dashboard: fake);
      await dashboard.load();
      fake.pending = ApiResult.failure('offline');
      await dashboard.countRequests();
      expect(dashboard.pendingRequests, 0);
      expect(dashboard.error, isNull);
    });

    test('says when requests arrived since the last count', () async {
      final fake = FakeDashboard();
      final dashboard = AdminDashboardViewModel(dashboard: fake);
      for (final (answer, isNews) in [
        // Those that waited before are not news.
        (ApiResult.success(4), false),
        (ApiResult.success(5), true),
        (ApiResult.success(5), false),
        (ApiResult.success(3), false),
        (ApiResult.success(4), true),
        // Without a connection for a while.
        (ApiResult<int>.failure('offline'), false),
        (ApiResult.success(4), false),
        (ApiResult.success(6), true),
      ]) {
        fake.pending = answer;
        expect(await dashboard.countRequests(), isNews, reason: '${answer.data}');
      }
    });

    test('knows a refusal from another failure', () async {
      final fake = FakeDashboard();
      final dashboard = AdminDashboardViewModel(dashboard: fake);
      for (final (message, denied) in [
        ('Status 403', true),
        ('Administrator access is required', true),
        ('offline', false),
      ]) {
        fake.data = ApiResult.failure(message);
        await dashboard.load();
        expect(dashboard.error, message);
        expect(dashboard.accessDenied, denied, reason: message);
      }
    });

    test('a section is read when it is opened first, and by a refresh',
        () async {
      final fake = FakeDashboard();
      final dashboard = AdminDashboardViewModel(dashboard: fake);
      await dashboard.load();
      fake.calls.clear();
      for (final section in [
        AdminSection.reservations,
        AdminSection.customers,
        AdminSection.popularity,
      ]) {
        final opening = dashboard.select(section);
        expect(dashboard.section, section);
        expect(dashboard.isLoadingSection, isTrue);
        await opening;
        expect(dashboard.isLoadingSection, isFalse);
        await dashboard.select(AdminSection.offers);
        await dashboard.select(section);
      }
      expect(fake.calls, ['reservations', 'customers', 'popularity']);
      expect(dashboard.reservations, hasLength(1));
      expect(dashboard.popularity, isNotNull);

      fake.calls.clear();
      await dashboard.refresh();
      expect(fake.calls, ['pending', 'overview', 'popularity']);
      await dashboard.select(AdminSection.partners);
      fake.calls.clear();
      await dashboard.refresh();
      expect(fake.calls, ['pending', 'overview']);
    });

    test('a section that failed says so until another is chosen', () async {
      final fake = FakeDashboard()..booked = ApiResult.failure('offline');
      final dashboard = AdminDashboardViewModel(dashboard: fake);
      await dashboard.load();
      await dashboard.select(AdminSection.reservations);
      expect(dashboard.error, 'offline');
      expect(dashboard.isLoadingSection, isFalse);
      await dashboard.select(AdminSection.overview);
      expect(dashboard.error, isNull);
    });

    test('finds customers by name or address', () async {
      final dashboard = AdminDashboardViewModel(dashboard: FakeDashboard());
      await dashboard.select(AdminSection.customers);
      expect(dashboard.customers, hasLength(2));
      dashboard.customerQuery = ' MONA@ ';
      expect(dashboard.customers.single.name, 'Mona');
      dashboard.customerQuery = 'sal';
      expect(dashboard.customers.single.name, 'Salem');
      dashboard.customerQuery = 'nobody';
      expect(dashboard.customers, isEmpty);
    });
  });

  group('the dinar rate', () {
    test('starts with the known rate, then shows the stored one', () async {
      final rate = LydRateViewModel(rates: FakeRates());
      expect(rate.text, '6.4');
      await rate.refresh();
      expect(rate.text, '6.5');
    });

    test('is written without needless zeros', () {
      for (final (value, text) in [
        (6.0, '6'),
        (10.0, '10'),
        (4.8125, '4.8125'),
        (5.10, '5.1'),
      ]) {
        expect(LydRateViewModel(rates: FakeRates()..unitsPerUsd = value).text,
            text);
      }
    });

    test('is saved between 0.1 and 1000 only', () async {
      final fake = FakeRates();
      final rate = LydRateViewModel(rates: fake);
      for (final wrong in ['', '0', '0.09', '1000.1', '1.2.3']) {
        expect(rate.isValid(wrong), isFalse, reason: wrong);
        expect(await rate.save(wrong), isNull);
      }
      expect(fake.calls, isEmpty);
      expect(rate.isValid('0.1') && rate.isValid('1000'), isTrue);

      final saving = rate.save(' 7.25 ');
      expect(rate.isSaving, isTrue);
      expect((await saving)?.data, 7.25);
      expect(rate.isSaving, isFalse);
      expect(fake.calls, [7.25, 'refresh']);
      expect(rate.text, '7.25');
    });

    test('shows what was stored, even when reading it again fails', () async {
      final fake = FakeRates()..canRefresh = false;
      final rate = LydRateViewModel(rates: fake);
      expect((await rate.save('7'))?.isSuccess, isTrue);
      expect(rate.text, '7');
    });

    test('a refused rate is reported and changes nothing', () async {
      final fake = FakeRates()..refusal = 'no';
      final rate = LydRateViewModel(rates: fake);
      expect((await rate.save('7'))?.errorMessage, 'no');
      expect(rate.isSaving, isFalse);
      expect(rate.text, '6.4');
    });
  });

  group('the partners', () {
    test('are listed without the attraction accounts', () async {
      final partners = AdminPartnersViewModel(partners: FakePartners());
      await partners.reload();
      expect(partners.items, hasLength(2));
      expect(partners.listed.single.id, 1);
      expect(partners.legacyError, isNull);
    });

    test('stay visible when only the old accounts cannot be read', () async {
      final fake = FakePartners()..legacy = ApiResult.failure('offline');
      final partners = AdminPartnersViewModel(partners: fake);
      await partners.reload();
      expect(partners.error, isNull);
      expect(partners.legacyError, 'offline');
      fake.legacy = ApiResult.success([_oldPartner]);
      await partners.reload();
      expect(partners.legacyError, isNull);
      expect(partners.legacy.single.name, 'Museum');
    });

    test('are read again after every stored change', () async {
      final fake = FakePartners();
      final partners = AdminPartnersViewModel(partners: fake);
      for (final (change, call) in [
        (
          () => partners.add(name: 'A', email: 'a@b.ly', serviceType: 'car'),
          ('add', 'A', 'a@b.ly', 'car')
        ),
        (() => partners.disable(1), ('disable', 1)),
        (() => partners.activate(1), ('activate', 1)),
        (() => partners.retire(9, const [{}]), ('retire', 9, 1)),
      ]) {
        fake.calls.clear();
        final saving = change();
        expect(partners.isSaving, isTrue);
        expect((await saving).isSuccess, isTrue);
        expect(partners.isSaving, isFalse);
        await pumpEventQueue();
        expect(fake.calls, [call, 'all', 'legacy']);
      }
      fake.calls.clear();
      fake.stored = ApiResult.failure('no');
      expect((await partners.disable(1)).errorMessage, 'no');
      await pumpEventQueue();
      expect(fake.calls, [('disable', 1)]);
    });

    test('need a real e-mail address', () {
      for (final (text, valid) in [
        (' a@b.ly ', true),
        ('', false),
        ('a@b', false),
        ('a b@c.ly', false),
      ]) {
        expect(AdminPartnersViewModel.isEmail(text), valid, reason: text);
      }
    });
  });

  test('old attraction listings are left out unless a place is chosen', () {
    final review = LegacyReviewViewModel(_oldPartner);
    expect(review.choice(1), LegacyReviewViewModel.omit);
    review.choose(1, LegacyReviewViewModel.create);
    review.choose(2, LegacyReviewViewModel.existing('arch'));
    expect(review.decisions, [
      {'listing_id': 1, 'action': 'create'},
      {'listing_id': 2, 'action': 'existing', 'monument_id': 'arch'},
      {'listing_id': 3, 'action': 'omit'},
    ]);
  });
}

final _oldPartner = LegacyAttractionPartner.fromJson({
  'id': 9,
  'name': 'Museum',
  'status': 'active',
  'accounts': <String>[],
  'listings': [
    for (final (id, type) in [
      (1, 'attraction'),
      (2, 'attraction'),
      (3, 'attraction'),
      (4, 'hotel'),
    ])
      {'id': id, 'type': type, 'title': 'L$id'},
  ],
});

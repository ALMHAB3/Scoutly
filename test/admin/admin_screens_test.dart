import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/admin/view_models/admin_catalog_view_models.dart';
import 'package:scoutly/features/admin/view_models/partner_dashboard_view_model.dart';
import 'package:scoutly/features/admin/view_models/partner_listing_form_view_model.dart';
import 'package:scoutly/features/admin/view_models/transfer_driver_view_model.dart';
import 'package:scoutly/features/admin/views/admin_catalog_tabs.dart';
import 'package:scoutly/features/admin/views/partner_dashboard_screen.dart';
import 'package:scoutly/features/admin/views/widgets/transfer_driver_sheet.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/flight_model.dart';

import 'fakes.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

Future<void> _open(WidgetTester tester, Widget page) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: Scaffold(body: page),
  ));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _partner(WidgetTester tester, FakePartner fake) => _open(
      tester,
      PartnerDashboardScreen(
        create: () => PartnerDashboardViewModel(
            partner: fake, ratingDelay: Duration.zero),
        createForm: ({required type, existing}) => PartnerListingFormViewModel(
          type: type,
          existing: existing,
          partner: fake,
          searchDelay: Duration.zero,
        ),
      ),
    );

void main() {
  testWidgets('a wrong field out of sight stops an offer and is scrolled to',
      (tester) async {
    final catalog = FakeCatalog();
    await _open(tester,
        AdminOffersTab(create: () => AdminOffersViewModel(catalog: catalog)));
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(_field(_l10n.adminTitle), '');
    final price = _field(_l10n.adminOriginalPrice);
    await tester.ensureVisible(price);
    await tester.enterText(price, '900');
    await tester.pump();
    expect(_field(_l10n.adminTitle).hitTestable(), findsNothing);

    await tester.tap(find.text(_l10n.partnerSave));
    await tester.pumpAndSettle();
    expect(catalog.calls, isNot(contains(('save', '', 'tripoli'))));
    expect(find.text(_l10n.partnerRequiredField).hitTestable(), findsOneWidget);
  });

  testWidgets('a partner writes a listing: the city fills the country in',
      (tester) async {
    final fake = FakePartner()..user = user(role: 'partner', service: 'travel');
    await _partner(tester, fake);
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.inventory_2_outlined)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.partnerCreateListing));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.partnerSave));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.partnerRequiredField), findsNWidgets(2));

    await tester.enterText(_field(_l10n.partnerListingTitle), 'A week');
    await tester.enterText(_field(_l10n.partnerCity), 'Trip');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Libya'), findsOneWidget);
    await tester.tap(find.text(_l10n.partnerSave));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.partnerInvalidPrice), findsOneWidget);

    final price = _field(_l10n.partnerPrice);
    await tester.ensureVisible(price);
    await tester.enterText(price, '100');
    await tester.tap(find.text(_l10n.partnerSave));
    await tester.pumpAndSettle();
    expect(fake.calls, contains(('save', 'A week')));
    expect(find.text(_l10n.partnerListingSaved), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('an airport found by the server can be chosen', (tester) async {
    final fake = FakePartner()
      ..user = user(role: 'partner', service: 'airline')
      ..lists = [
        ApiResult.success([
          listing('flight', attributes: {'origin_code': 'MJI'})
        ])
      ]
      ..onSearch = (_) async => [
            AirportOption.fromJson(
                {'code': 'TIP', 'city': 'Tripoli', 'country': 'Libya'})
          ];
    await _partner(tester, fake);
    await tester.tap(find.descendant(
        of: find.byType(NavigationBar),
        matching: find.byIcon(Icons.inventory_2_outlined)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byIcon(Icons.edit_outlined));
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    final origin = find.widgetWithText(TextFormField, 'Tripoli [MJI]');
    await tester.enterText(origin, 'Trip');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Tripoli [TIP]'), findsOneWidget);
  });

  testWidgets('the driver of a ride is corrected before it is stored',
      (tester) async {
    final fake = FakePartner()
      ..assigned = ApiResult.success({
        'driver_name': 'Ali',
        'driver_phone': 'x',
        'vehicle_plate': '5-1',
      });
    await _open(
        tester,
        TransferDriverSheet(
            create: () => TransferDriverViewModel(42, partner: fake)));
    await tester.tap(find.byKey(const ValueKey('driver-save')));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.partnerDriverPhoneInvalid), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('driver-phone')), '0912345678');
    await tester.tap(find.byKey(const ValueKey('driver-save')));
    await tester.pump();
    expect(fake.calls.last, ('assign', 42, 'Ali', '0912345678', '5-1', '', ''));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}

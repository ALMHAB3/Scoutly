import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/admin/views/widgets/admin_customer_tile.dart';
import 'package:scoutly/features/admin/views/widgets/admin_reservation_tile.dart';
import 'package:scoutly/features/admin/views/widgets/partner_customers_view.dart';
import 'package:scoutly/features/auth/views/register_screen.dart';
import 'package:scoutly/features/chatbot/views/widgets/package_form_fields.dart';
import 'package:scoutly/features/flight_booking/view_models/flight_traveler.dart';
import 'package:scoutly/features/flight_booking/views/widgets/flight_traveler_card.dart';
import 'package:scoutly/features/requests/views/widgets/passport_request_card.dart';
import 'package:scoutly/features/visa/view_models/admin_visa_view_model.dart';
import 'package:scoutly/features/visa/views/admin_visa_screen.dart';
import 'package:scoutly/global_widgets/phone_field.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/admin_dashboard_model.dart';
import 'package:scoutly/models/customer_request.dart';
import 'package:scoutly/models/flight_checkout_passenger.dart';

import 'visa/fakes.dart';

/// A phone number is read from left to right in Arabic too: the code of the
/// country, then the number.
void main() {
  Future<void> show(WidgetTester tester, String language, Widget page) async {
    tester.view.physicalSize = const Size(393, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: page,
    ));
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Whether the plus sign in [shown] is drawn before the digits.
  void expectPlusFirst(WidgetTester tester, Finder shown) {
    final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: shown, matching: find.byType(RichText)));
    final plus = text.text.toPlainText().indexOf('+');
    double left(int at) => text
        .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + 1))
        .single
        .left;
    expect(left(plus), lessThan(left(plus + 1)));
  }

  Finder phoneInput(String hint) => find.byWidgetPredicate(
      (widget) => widget is TextField && widget.decoration?.hintText == hint);

  for (final language in ['ar', 'en']) {
    final l10n = lookupAppLocalizations(Locale(language));

    testWidgets('registering: the code is left of the number ($language)',
        (tester) async {
      await show(tester, language, const RegisterScreen());
      final field = phoneInput(l10n.phoneHint);
      await tester.enterText(field, '912345678');
      await tester.pump();

      final code = find.text('+218');
      final number =
          find.descendant(of: field, matching: find.byType(EditableText));
      expect(tester.getRect(code).right,
          lessThanOrEqualTo(tester.getRect(number).left));
      expect(tester.getRect(find.text('🇱🇾')).right,
          lessThanOrEqualTo(tester.getRect(code).left));
      expect(
          tester.widget<EditableText>(number).textDirection, TextDirection.ltr);
      expectPlusFirst(tester, code);

      // The icon stays in line with the icons of the other fields.
      expect(
          tester.getCenter(find.byIcon(Icons.phone_outlined)).dx,
          closeTo(
              tester.getCenter(find.byIcon(Icons.mail_outline_rounded)).dx, 2));

      // The scene above the form keeps moving, so nothing settles.
      await tester.tap(code);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expectPlusFirst(tester, find.text('+20'));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('the profile: the code is left of the number ($language)',
        (tester) async {
      final full = TextEditingController(text: '+218912345678');
      addTearDown(full.dispose);
      await show(tester, language,
          Scaffold(body: PhoneField(controller: full, label: l10n.phoneLabel)));

      final code = find.text('+218');
      final number = find.byType(EditableText);
      expect(tester.getRect(code).right,
          lessThanOrEqualTo(tester.getRect(number).left));
      expect(
          tester.widget<EditableText>(number).textDirection, TextDirection.ltr);
      expectPlusFirst(tester, code);
      expect(full.text, '+218912345678');

      await tester.tap(code);
      await tester.pumpAndSettle();
      expectPlusFirst(tester, find.text('+20'));
    });
  }

  FlightTravelerCard travelerCard({required bool isOpen}) {
    final keys = {
      for (final field in TravelerField.values)
        field: GlobalKey<FormFieldState<String>>(),
    };
    return FlightTravelerCard(
      number: 1,
      traveler: FlightTraveler(
          const FlightCheckoutPassenger(phone: '+218912345678'),
          isOpen: isOpen),
      enabled: true,
      keyOf: (field) => keys[field]!,
      problemOf: (_) => null,
      onChanged: (_) {},
      onToggle: () {},
    );
  }

  testWidgets('a number typed with its code starts at the left',
      (tester) async {
    await show(tester, 'ar',
        Scaffold(body: ListView(children: [travelerCard(isOpen: true)])));
    TextField field() =>
        tester.widget<TextField>(find.byWidgetPredicate((widget) =>
            widget is TextField && widget.controller!.text == '+218912345678'));
    expect(field().textDirection, TextDirection.ltr);

    final phone = TextEditingController(text: '+218912345678');
    addTearDown(phone.dispose);
    await show(
        tester,
        'ar',
        Scaffold(
            body: PackageTextField(
                controller: phone,
                label: 'الهاتف',
                icon: Icons.phone_outlined,
                textDirection: TextDirection.ltr)));
    expect(field().textDirection, TextDirection.ltr);
  });

  testWidgets('a number that is shown starts with its code', (tester) async {
    await show(tester, 'ar',
        Scaffold(body: ListView(children: [travelerCard(isOpen: false)])));
    expectPlusFirst(tester, find.textContaining('+218912345678'));

    await show(
        tester,
        'ar',
        const Scaffold(
          body: PartnerCustomersView(isWide: false, customers: [
            AdminCustomer(
                id: '1',
                name: 'سالم',
                email: '',
                phone: '+218912345678',
                joinedAt: null,
                reservationCount: 2),
          ]),
        ));
    expectPlusFirst(tester, find.textContaining('+218912345678'));

    for (final shown in [
      const AdminCustomerTile(
          customer: AdminCustomer(
              id: '1',
              name: 'سالم',
              email: 'salem@example.com',
              phone: '+218912345678',
              joinedAt: null,
              reservationCount: 2)),
      AdminReservationTile(
          detailed: true,
          reservation: AdminReservation.fromJson(const {
            'type': 'Hotel',
            'customer_name': 'سالم',
            'customer_phone': '+218912345678',
          })),
      PassportRequestCard(
          request: PassportRequest.fromJson(const {
        'id': 1,
        'customer_name': 'سالم',
        'customer_phone': '+218912345678',
      })),
    ]) {
      await show(tester, 'ar', Scaffold(body: ListView(children: [shown])));
      expectPlusFirst(tester, find.textContaining('+218912345678'));
    }

    await show(tester, 'ar',
        AdminVisaScreen(create: () => AdminVisaViewModel(visas: FakeVisas())));
    await tester.pumpAndSettle();
    expectPlusFirst(tester, find.textContaining('+39 333 123 4567'));
  });
}

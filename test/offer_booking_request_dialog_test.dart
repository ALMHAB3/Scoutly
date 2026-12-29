import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/trips/presentation/screens/offer_booking_request_screens.dart';
import 'package:scoutly/l10n/app_localizations.dart';

Future<void> _openRequestDialog(
  WidgetTester tester,
  ValueChanged<OfferBookingRequestDraft?> onResult,
) async {
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('ar'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            onResult(await showOfferBookingRequestDialog(context));
          },
          child: const Text('Open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('traveler count accepts typed Arabic numerals', (tester) async {
    OfferBookingRequestDraft? submitted;
    await _openRequestDialog(tester, (value) => submitted = value);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.first, '٣');
    await tester.tap(find.text('إرسال الطلب'));
    await tester.pumpAndSettle();

    expect(submitted?.travelers, 3);
  });

  testWidgets('traveler count outside the range is rejected', (tester) async {
    OfferBookingRequestDraft? submitted;
    await _openRequestDialog(tester, (value) => submitted = value);

    await tester.enterText(find.byType(TextField).first, '11');
    await tester.tap(find.text('إرسال الطلب'));
    await tester.pumpAndSettle();

    expect(find.text('اكتب عددًا صحيحًا من 1 إلى 10.'), findsOneWidget);
    expect(submitted, isNull);
  });
}

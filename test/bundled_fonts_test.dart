import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:scoutly/core/constants/app_fonts.dart';
import 'package:scoutly/core/constants/app_theme.dart';
import 'package:scoutly/global_widgets/ui/ui.dart';
import 'package:scoutly/features/trips/presentation/screens/trip_details_screen.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/trip_model.dart';

void main() {
  testWidgets('every font the app uses ships with it', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    addTearDown(() => GoogleFonts.config.allowRuntimeFetching = true);
    final assets =
        (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets();
    for (final family in ['Cairo', 'PlusJakartaSans', 'Poppins']) {
      for (final weight in [
        'Regular',
        'Medium',
        'SemiBold',
        'Bold',
        'ExtraBold'
      ]) {
        expect(assets, contains('assets/fonts/google/$family-$weight.ttf'));
      }
    }
    await tester.runAsync(AppFonts.preload);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the trip details title is light on its dark header',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: TripDetailsScreen(
        trip: TripModel(
          id: 1,
          originCode: 'MJI',
          originCity: 'Tripoli',
          destinationCode: 'BEN',
          destinationCity: 'Benghazi',
          departureDate: DateTime(2027, 1, 12),
          flightNumber: 'DM101',
          isDirect: true,
        ),
      ),
    ));
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)));
    final title = tester.widget<Text>(find.text(l10n.tripDetails).first);
    expect(title.style?.color, Colors.white);
    expect(
        tester.widget<SliverAppBar>(find.byType(SliverAppBar)).foregroundColor,
        Colors.white);
    // Let the entrance animations finish before the test ends.
    await tester.pump(const Duration(seconds: 2));
  });

  for (final variant in AppButtonVariant.values) {
    testWidgets('$variant button text uses the app font', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme(isArabic: true),
        home: Scaffold(
          body: AppButton(
            onPressed: () {},
            variant: variant,
            child: const Text('إرسال'),
          ),
        ),
      ));
      final text = tester.widget<RichText>(find.descendant(
          of: find.byType(AppButton), matching: find.byType(RichText)));
      expect(text.text.style?.fontFamily, startsWith('Cairo'));
    });
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/presentation/widgets/announcement_board.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/announcement_model.dart';

void main() {
  testWidgets('linked offer announcement opens its selected destination',
      (tester) async {
    Announcement? opened;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 390,
            height: 180,
            child: AnnouncementBoard(
              announcements: const [
                Announcement(
                  id: 'announcement-1',
                  title: 'Tripoli week',
                  target: AnnouncementTarget.offers,
                  offerId: 'tripoli-week',
                ),
              ],
              onOpenTarget: (announcement) async {
                opened = announcement;
              },
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Tripoli week'));
    await tester.pumpAndSettle();

    expect(opened?.offerId, 'tripoli-week');
    expect(find.byType(BottomSheet), findsNothing);
  });
}

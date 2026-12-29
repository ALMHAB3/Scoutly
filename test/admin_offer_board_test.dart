import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/admin/presentation/screens/admin_catalog_management.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final ar = lookupAppLocalizations(const Locale('ar'));

  Future<_Server> open(WidgetTester tester, {required bool announced}) async {
    tester.view.physicalSize = const Size(500, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FlutterSecureStorage.setMockInitialValues({'auth_token': 'admin'});
    SharedPreferences.setMockInitialValues({});
    final server = _Server(announced);
    ApiService.instance.httpClientAdapterForTesting = server;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Scaffold(
          body: AdminCatalogManagement(kind: AdminCatalogKind.offers)),
    ));
    await _wait(tester);
    return server;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpWidget(const SizedBox.shrink());
  }

  testWidgets('the admin puts an offer on the board from its form',
      (tester) async {
    final server = await open(tester, announced: false);
    expect(find.textContaining('تقدير'), findsNothing);
    expect(find.text(ar.adminOfferOnBoard), findsNothing);
    await tester.tap(find.byIcon(Icons.edit_outlined));
    await _wait(tester);
    final onBoard = find.byKey(const ValueKey('offer-on-board'));
    expect(tester.widget<SwitchListTile>(onBoard).value, isFalse);
    // One price for everything becomes the nightly price of the form.
    expect(find.text('250.00'), findsOneWidget);
    await tester.tap(onBoard);
    await tester.pump();
    await tester.tap(find.text(ar.partnerSave));
    await _wait(tester);
    expect(server.saved?['announced'], isTrue);
    expect(server.saved?['badge'], '');
    await close(tester);
  });

  testWidgets('announcing an announced offer edits its announcement',
      (tester) async {
    await open(tester, announced: true);
    expect(find.text(ar.adminOfferOnBoard), findsOneWidget);
    await tester.tap(find.text(ar.adminOfferAnnouncement));
    await _wait(tester);
    expect(find.text(ar.announcementEdit), findsOneWidget);
    expect(find.text('عرض الشتاء'), findsOneWidget);
    await close(tester);
  });
}

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester
        .runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

class _Server implements HttpClientAdapter {
  _Server(this.announced);

  final bool announced;
  Map<String, dynamic>? saved;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.method == 'PUT') {
      saved = Map<String, dynamic>.from(options.data as Map);
    }
    return ResponseBody.fromString(
      jsonEncode({
        'offers': [
          {
            'id': 'tripoli',
            'title': 'Tripoli week',
            'location': 'Tripoli',
            'country': 'Libya',
            'description': 'A week',
            'price_per_person': 500,
            'duration_nights': 2,
            'badge': 'Estimated · تقديري',
            'announced': announced,
          }
        ],
        'flights': <Object>[],
        'announcements': [
          {
            'id': 9,
            'title_ar': 'عرض الشتاء',
            'target': 'offer',
            'offer_id': 'tripoli',
            'status': 'live',
          }
        ],
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

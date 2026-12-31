import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/home/views/widgets/home_monuments_carousel.dart';
import 'package:scoutly/global_widgets/app_network_image.dart';
import 'package:scoutly/models/attraction_model.dart';

AttractionModel _place(int index) => AttractionModel(
      id: '$index',
      name: 'Landmark $index',
      city: 'City $index',
      country: 'Libya',
      description: '',
      category: 'historical',
      rating: 3,
      reviewCount: 0,
      latitude: 32,
      longitude: 13,
      tags: const [],
    );

Widget _app({bool disableAnimations = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(
          body: HomeMonumentsCarousel(
            monuments: List.generate(6, _place),
            onTap: (_) {},
          ),
        ),
      ),
    );

double _offset(WidgetTester tester) =>
    tester.widget<ListView>(find.byType(ListView)).controller!.offset;

Future<void> _wait(WidgetTester tester) async {
  await tester.pump(HomeMonumentsCarousel.interval);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('cards move on by themselves and start over at the end',
      (tester) async {
    await tester.pumpWidget(_app());
    expect(_offset(tester), 0);

    await _wait(tester);
    expect(_offset(tester), 232);

    final seen = <double>{};
    for (var i = 0; i < 6; i++) {
      await _wait(tester);
      seen.add(_offset(tester));
    }
    expect(seen, contains(0));
  });

  testWidgets('cards stay still while held and when animations are off',
      (tester) async {
    await tester.pumpWidget(_app());
    final finger =
        await tester.startGesture(tester.getCenter(find.byType(ListView)));
    await _wait(tester);
    expect(_offset(tester), 0);
    await finger.up();
    await tester.pumpAndSettle();

    await tester.pumpWidget(_app(disableAnimations: true));
    await _wait(tester);
    expect(_offset(tester), 0);
  });

  test('Wikimedia photos name the client and can use the original file', () {
    const thumbnail = 'https://upload.wikimedia.org/wikipedia/commons/thumb/'
        '3/3c/Cyrene8.jpg/960px-Cyrene8.jpg';
    expect(AppNetworkImage.originalPhotoOf(thumbnail),
        'https://upload.wikimedia.org/wikipedia/commons/3/3c/Cyrene8.jpg');
    expect(
        AppNetworkImage.originalPhotoOf('https://example.com/a.jpg'), isNull);
    // Wikimedia asks for a way to reach who sends the requests.
    expect(AppNetworkImage.headersFor(thumbnail),
        {'User-Agent': 'Scoutly/1.0 (https://scoutly.ly)'});
    expect(AppNetworkImage.headersFor('https://example.com/a.jpg'), isNull);
    expect(
        AppNetworkImage.headersFor('https://notwikimedia.org/a.jpg'), isNull);
  });
}

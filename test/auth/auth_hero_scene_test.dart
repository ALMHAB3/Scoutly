import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/auth/views/widgets/auth_hero_scene.dart';
import 'package:scoutly/global_widgets/camel_gait.dart';
import 'package:scoutly/global_widgets/herd_camel.dart';

const scenePicture = AssetImage('assets/images/auth_scene.png');

/// The ground under the houses next to the trail, from the design file.
final houses = [
  for (final corners in const [
    [
      Offset(16.8, 330.2),
      Offset(33.7, 320.4),
      Offset(50.7, 330.2),
      Offset(33.7, 340)
    ],
    [
      Offset(41, 317.6),
      Offset(55.6, 309.2),
      Offset(70.1, 317.6),
      Offset(55.6, 326)
    ],
    [
      Offset(169.5, 368),
      Offset(186.5, 358.2),
      Offset(203.5, 368),
      Offset(186.5, 377.8)
    ],
    [
      Offset(193.8, 355.4),
      Offset(208.4, 347),
      Offset(222.9, 355.4),
      Offset(208.4, 363.8)
    ],
  ])
    Path()..addPolygon(corners, true),
];

void main() {
  Future<void> open(WidgetTester tester, {bool still = false}) =>
      tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: const AuthHeroScene(),
        ),
      ));

  /// The left top of every camel on the screen, and its feet on the ground.
  Map<String, ({Offset corner, Map<CamelLeg, Offset> feet})> herd(
      WidgetTester tester) {
    final herd = <String, ({Offset corner, Map<CamelLeg, Offset> feet})>{};
    for (final element in find.byType(HerdCamel).evaluate()) {
      final camel = element.widget as HerdCamel;
      final box = element.renderObject! as RenderBox;
      final gait = HerdCamel.gaitOn(camel.slope);
      herd[camel.asset] = (
        corner: box.localToGlobal(Offset.zero),
        feet: {
          for (final leg in CamelLeg.values)
            if (gait.leg(leg, camel.strides) case final pose
                when pose.isPlanted)
              leg: box.localToGlobal(pose.foot * (box.size.width / 88)),
        },
      );
    }
    return herd;
  }

  List<double> strides(WidgetTester tester) => [
        for (final camel
            in tester.widgetList<HerdCamel>(find.byType(HerdCamel)))
          camel.strides,
      ];

  testWidgets('the herd walks its trail without slipping', (tester) async {
    await open(tester);
    await tester.pump(const Duration(milliseconds: 100));
    var stood = 0;
    for (var step = 0; step < 30; step++) {
      final before = herd(tester);
      expect(before, hasLength(7));
      await tester.pump(const Duration(milliseconds: 100));
      final now = herd(tester);
      for (final asset in before.keys) {
        final way = now[asset]!.corner - before[asset]!.corner;
        if (way.dx < 0) continue; // starts the trail again
        expect(way.distance, greaterThan(0.5));
        for (final MapEntry(key: leg, value: foot)
            in before[asset]!.feet.entries) {
          final next = now[asset]!.feet[leg];
          if (next == null) continue;
          expect((next - foot).distance, lessThan(0.03), reason: '$asset $leg');
          stood++;
        }
      }
    }
    expect(stood, greaterThan(300));
  });

  testWidgets('the camels of the herd are not in step', (tester) async {
    await open(tester);
    await tester.pump(const Duration(milliseconds: 100));
    final parts = {for (final s in strides(tester)) (s % 1).toStringAsFixed(1)};
    expect(parts.length, greaterThan(4));
  });

  testWidgets('the herd stands still with reduced motion', (tester) async {
    await open(tester, still: true);
    final corners = [for (final c in herd(tester).values) c.corner];
    final before = strides(tester);
    expect(corners, hasLength(7));
    await tester.pump(const Duration(seconds: 1));
    expect([for (final c in herd(tester).values) c.corner], corners);
    expect(strides(tester), before);
  });

  /// The feet of the camels on the ground and all pictures, in the scene.
  RenderBox scene(WidgetTester tester) =>
      tester.renderObject(find.image(scenePicture).first);
  Rect place(RenderBox box, RenderBox scene) =>
      box.localToGlobal(Offset.zero, ancestor: scene) & box.size;

  testWidgets('no camel sets a foot in a house', (tester) async {
    await open(tester);
    for (var step = 0; step < 350; step++) {
      await tester.pump(const Duration(milliseconds: 200));
      for (final element in find.byType(HerdCamel).evaluate()) {
        final camel = element.widget as HerdCamel;
        final box = element.renderObject! as RenderBox;
        for (final leg in CamelLeg.values) {
          final pose = HerdCamel.gaitOn(camel.slope).leg(leg, camel.strides);
          final foot = box.localToGlobal(pose.foot * (box.size.width / 88),
              ancestor: scene(tester));
          for (final house in houses) {
            expect(house.contains(foot), isFalse,
                reason: '${camel.asset} at $foot in ${house.getBounds()}');
          }
        }
      }
    }
  });

  testWidgets('what passes behind the houses by the road stays behind them',
      (tester) async {
    // A test has no sensor that tells how the phone is tilted.
    const sensors = 'dev.fluttercommunity.plus/sensors';
    for (final channel in const ['method', 'accelerometer']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          MethodChannel('$sensors/$channel'), (_) async => null);
    }
    await tester.binding.setSurfaceSize(AuthHeroScene.sceneSize);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final view = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: RepaintBoundary(key: view, child: const AuthHeroScene()),
    ));
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    // The middle of each roof.
    final roofs = [
      for (final roof in const [Offset(33.7, 315), Offset(55.6, 308)])
        scene(tester).localToGlobal(roof),
    ];
    for (var step = 0; step < 70; step++) {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final colors = await tester.runAsync(() async {
        final image = await (view.currentContext!.findRenderObject()!
                as RenderRepaintBoundary)
            .toImage();
        final bytes = (await image.toByteData())!;
        return [
          for (final roof in roofs)
            bytes.getUint32(
                    4 * (roof.dy.round() * image.width + roof.dx.round())) >>
                8,
        ];
      });
      expect(colors, [0xD98A62, 0xE4D2C0], reason: '$step s');
    }
  });

  testWidgets('the bus waits until the herd is off the road', (tester) async {
    await open(tester);
    var waited = 0, drove = 0;
    double? busBefore;
    for (var step = 0; step < 1400; step++) {
      await tester.pump(const Duration(milliseconds: 100));
      final bus = place(
          tester.renderObject(
              find.image(const AssetImage('assets/images/auth_bus.png'))),
          scene(tester));
      for (final element in find.byType(HerdCamel).evaluate()) {
        final camel = place(element.renderObject! as RenderBox, scene(tester));
        // Off the road it may walk in front of the bus.
        final isPast = camel.left > 42;
        expect(isPast || !camel.overlaps(bus), isTrue,
            reason: '$camel in the bus $bus after ${step / 10} s');
      }
      if (busBefore == bus.left) waited++;
      if (busBefore != bus.left) drove++;
      busBefore = bus.left;
    }
    expect(waited, greaterThan(200));
    expect(drove, greaterThan(200));
  });

  testWidgets('the camels keep their places in the herd', (tester) async {
    await open(tester);
    List<Offset> places() => [
          for (final camel in find.byType(HerdCamel).evaluate())
            place(camel.renderObject! as RenderBox, scene(tester)).bottomCenter,
        ];
    double closest() {
      final all = places();
      return [
        for (final a in all)
          for (final b in all)
            if (a != b) (a - b).distance,
      ].reduce(math.min);
    }

    for (var step = 0; step < 600; step++) {
      await tester.pump(const Duration(milliseconds: 200));
      expect(closest(), greaterThan(25), reason: '${step / 5} s');
    }
  });
}

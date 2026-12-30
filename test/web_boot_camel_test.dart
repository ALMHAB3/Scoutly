import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/global_widgets/camel_gait.dart';
import 'package:scoutly/global_widgets/walking_rider.dart';

/// The page that shows before the app starts on the web has the camel of
/// [WalkingRider] too, in plain CSS. After a change of the walk, write it with
/// `flutter test test/web_boot_camel_test.dart --update-goldens`.
void main() {
  const gait = WalkingRider.gait, shape = WalkingRider.legShape;
  const steps = 20;
  const begin = '/* The walk of the camel, from WalkingRider. */';
  const end = '/* End of the walk. */';

  String number(double value) {
    final text = value.toStringAsFixed(2);
    return text.contains('.') && double.parse(text) == 0 ? '0' : text;
  }

  String degrees(double angle) => '${number(angle * 180 / math.pi)}deg';
  String percent(double length) =>
      '${number(length / WalkingRider.side * 100)}%';

  String keyframes(String name, String Function(double t) transform) => [
        '    @keyframes scoutly-camel-$name {',
        for (var i = 0; i <= steps; i++)
          '      ${number(i / steps * 100)}% { transform: '
              '${transform(i / steps)}; }',
        '    }',
      ].join('\n');

  String origin(String part, Offset point) =>
      '    #scoutly-boot-splash .boot-$part { transform-origin: '
      '${percent(point.dx)} ${percent(point.dy)}; }';

  /// How far a bone is turned from hanging straight down.
  double turn(Offset from, Offset to) =>
      math.atan2(from.dx - to.dx, to.dy - from.dy);

  String walk() {
    final hip = gait.hindHip;
    final pose = gait.leg(CamelLeg.nearHind, 0);
    final knee = hip + Offset(0, (pose.knee - pose.hip).distance);
    final foot = knee + Offset(0, (pose.foot - pose.knee).distance);
    return [
      begin,
      // The rider is above the middle of the dots.
      '    #scoutly-boot-splash .boot-camel { transform: translateX('
          '${percent(WalkingRider.side / 2 - WalkingRider.riderX)}); }',
      // All legs are drawn as the hind one; the front ones stand further on.
      '    #scoutly-boot-splash .boot-camel .boot-front { left: '
          '${percent(gait.frontHip.dx - hip.dx)}; }',
      '    #scoutly-boot-splash .boot-far { opacity: '
          '${WalkingRider.farOpacity}; }',
      origin('thigh', hip),
      origin('shin', knee),
      origin('foot', foot),
      origin('body', (gait.hindHip + gait.frontHip) / 2),
      origin('neck', WalkingRider.neck),
      for (final (name, leg) in [
        ('hind', CamelLeg.nearHind),
        ('front', CamelLeg.nearFront),
      ]) ...[
        keyframes('$name-thigh', (t) {
          final pose = gait.leg(leg, t);
          return 'translateY(${percent(pose.hip.dy - hip.dy)}) '
              'rotate(${degrees(turn(pose.hip, pose.knee))})';
        }),
        keyframes('$name-shin', (t) {
          final pose = gait.leg(leg, t);
          return 'rotate(${degrees(turn(pose.knee, pose.foot) - turn(pose.hip, pose.knee))})';
        }),
        keyframes('$name-foot', (t) {
          final pose = gait.leg(leg, t);
          return 'rotate(${degrees(pose.toeDrop - turn(pose.knee, pose.foot))})';
        }),
      ],
      keyframes('body', (t) {
        final body = gait.body(t);
        return 'translateY(${percent(body.offset.dy)}) '
            'rotate(${degrees(body.tilt)})';
      }),
      keyframes('neck', (t) => 'rotate(${degrees(gait.body(t).nod)})'),
      '    $end',
    ].join('\n');
  }

  test('the web page before the app has the same walk', () {
    final page = File('web/index.html');
    final text = page.readAsStringSync();
    final from = text.indexOf(begin), to = text.indexOf(end) + end.length;
    expect(from, isNonNegative);
    if (autoUpdateGoldenFiles) {
      page.writeAsStringSync(text.replaceRange(from, to, walk()));
    } else {
      expect(text.substring(from, to), walk());
    }
  });

  test('the legs on the web page are as thick as in the app', () {
    final text = File('web/index.html').readAsStringSync();
    final hip = gait.hindHip;
    final pose = gait.leg(CamelLeg.nearHind, 0);
    final bone = (pose.knee - pose.hip).distance;
    String taper(double top, double radiusA, double radiusB) {
      final side = math.acos((radiusA - radiusB) / bone);
      String at(double y, double radius, double angle) =>
          (Offset(hip.dx, y) + Offset.fromDirection(angle, radius))
              .let((p) => '${number(p.dx)} ${number(p.dy)}');
      const down = math.pi / 2;
      final a = number(radiusA), b = number(radiusB);
      return 'M${at(top + bone, radiusB, down - side)} '
          'A$b $b 0 0 1 ${at(top + bone, radiusB, down + side)} '
          'L${at(top, radiusA, down + side)} '
          'A$a $a 0 1 1 ${at(top, radiusA, down - side)} Z';
    }

    expect(
        text,
        contains(
            'id="boot-thigh" d="${taper(hip.dy, shape.hip, shape.knee)}"'));
    expect(
        text,
        contains(
            'id="boot-shin" d="${taper(hip.dy + bone, shape.knee, shape.foot)}"'));
    expect(
        text,
        contains('id="boot-foot" transform="translate(${number(hip.dx)} '
            '${number(hip.dy + 2 * bone)})"'));
  });

  test('the pictures of the web page are there', () {
    final sources = RegExp(r'src="assets/(assets/[^"]+)"')
        .allMatches(File('web/index.html').readAsStringSync());
    expect(sources, isNotEmpty);
    for (final source in sources) {
      expect(File(source.group(1)!).existsSync(), isTrue,
          reason: source.group(1));
    }
  });
}

extension<T> on T {
  R let<R>(R Function(T) use) => use(this);
}

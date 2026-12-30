import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../../core/motion/device_tilt.dart';
import '../../../../global_widgets/herd_camel.dart';

/// Isometric Tripoli scene on the auth screens, with the bus driving along
/// the road and the camel herd walking along its trail.
///
/// The static picture (sea, road, houses, palace) is one image. The bus and
/// each camel are separate images placed on top, in the scene's own
/// 390 x 440 coordinate space, so they line up with the road and the trail.
/// Two houses of it are drawn again over what passes behind them.
/// Tilting the phone leans the whole scene slightly (accelerometer).
/// With reduced motion turned on, everything stands still, the camels in the
/// middle of a step.
class AuthHeroScene extends StatefulWidget {
  final Alignment alignment;

  const AuthHeroScene({super.key, this.alignment = const Alignment(0, 0.25)});

  static const Size sceneSize = Size(390, 440);

  @override
  State<AuthHeroScene> createState() => _AuthHeroSceneState();
}

class _AuthHeroSceneState extends State<AuthHeroScene>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _seconds = ValueNotifier(0);

  /// Bus state, advanced frame by frame so it can brake and pull away.
  double _lastT = 0;
  double _busS = _busStart; // distance along the road
  double _busV = _busCruise; // scene units per second
  double _herdClearFor = _herdClearDelay; // seconds since the road was clear

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
      // A long frame (app paused, debugger) must not teleport the bus.
      final dt = (t - _lastT).clamp(0.0, 0.1);
      _lastT = t;
      _driveBus(t, dt);
      _seconds.value = t;
    });
  }

  void _resetMotion() {
    _lastT = 0;
    _busS = _busStart;
    _busV = _busCruise;
    _herdClearFor = _herdClearDelay;
    _seconds.value = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      if (_ticker.isActive) _ticker.stop();
      _resetMotion();
    } else if (!_ticker.isActive) {
      _resetMotion();
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ClipRect(
        // Tilting the phone leans the scene a little, like a diorama; it is
        // scaled up slightly so the leaned edges never show.
        child: TiltBuilder(
          builder: (context, tilt, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateX(tilt.dy * 0.06)
              ..rotateY(tilt.dx * 0.08)
              ..scaleByDouble(1.06, 1.06, 1, 1),
            child: child,
          ),
          child: FittedBox(
            fit: BoxFit.cover,
            alignment: widget.alignment,
            child: SizedBox.fromSize(
              size: AuthHeroScene.sceneSize,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned.fill(
                    child: Image(image: _scenePicture, fit: BoxFit.fill),
                  ),
                  ValueListenableBuilder<double>(
                    valueListenable: _seconds,
                    builder: (context, t, _) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _bus(),
                        ..._file(t, isBack: true),
                        _RoadsideHouses.picture,
                        ..._file(t, isBack: false),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Bus ──────────────────────────────────────────────────────────────

  static const double _busCruise = 52; // scene units per second
  static const double _busAccel = 26; // pulling away, units per second²
  static const double _busBrake = 34; // planned braking, units per second²
  static const double _busMaxBrake = 60; // hardest the bus ever brakes
  static final _RoadPath _road = _RoadPath(_roadPath);

  static const double _busSteer = 0.45;

  /// Point of the road the bus's wheels sit on in the artwork.
  static const Offset _busAnchor = Offset(215.0, 129.3);
  static final double _busStart = _road.distanceNearest(_busAnchor);
  static final double _busBaseAngle = _road.angleAt(_busStart);

  /// The bus drives left, so its front bumper is this far ahead of the
  /// wheels anchor along the road.
  static final double _busFront = _busAnchor.dx - _busSprite.rect.left;

  /// Where the bus waits for the herd: before the first place that camels
  /// cross the road. They cross it aslant, so it leaves them room to do so.
  static const double _busGap = 45;
  static final double _busStopAt = [
        for (final crossing in _crossings.values) crossing.roadS
      ].reduce(math.min) -
      _busFront -
      _busGap;

  /// How long the road must stay clear before the bus pulls away.
  static const double _herdClearDelay = 0.8;

  void _driveBus(double t, double dt) {
    if (_herdOnRoad(t)) {
      _herdClearFor = 0;
    } else {
      _herdClearFor += dt;
    }

    var target = _busCruise;
    if (_herdClearFor < _herdClearDelay) {
      final toStop = _busStopAt - _busS;
      // Only stop if the bus can still do it without slamming the brakes;
      // once past that point it is committed and drives on through.
      final needed = _busV * _busV / (2 * _busMaxBrake);
      if (toStop > -2 && toStop >= needed - 2) {
        target = math.min(
            _busCruise, math.sqrt(2 * _busBrake * math.max(0.0, toStop)));
      }
    }

    // Ease towards the target speed, so starting and stopping are gradual.
    final dv = target - _busV;
    _busV += dv.clamp(-_busMaxBrake * dt, _busAccel * dt);
    if (_busV < 0.5 && target == 0) _busV = 0;
    _busS = (_busS + _busV * dt) % _road.length;
  }

  Widget _bus() {
    final s = _busS;
    final p = _road.pointAt(s);
    // The bus is drawn in isometric side view, so turning it fully with the
    // road would lay it on its side. Steer it part of the way instead.
    final turn = (_road.angleAt(s) - _busBaseAngle) * _busSteer;
    final rect = _busSprite.rect;
    final anchor = _busAnchor - rect.topLeft;
    return Positioned(
      left: p.dx - anchor.dx,
      top: p.dy - anchor.dy,
      width: rect.width,
      height: rect.height,
      child: Transform(
        transform: Matrix4.identity()
          ..translateByDouble(anchor.dx, anchor.dy, 0, 1)
          ..rotateZ(turn)
          ..translateByDouble(-anchor.dx, -anchor.dy, 0, 1),
        child: Image(
          image: AssetImage(_busSprite.asset),
          fit: BoxFit.fill,
          // Smoother edges while it moves by fractions of a pixel.
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }

  // ── Camels ───────────────────────────────────────────────────────────

  /// The herd walks down to the right, as the footprints do, in two files.
  /// Places on the way are measured to the right.
  static const double _down = 94 / 181;
  static const double _camelSpeed = 4.9;
  static const double _wayFrom = -37; // out of sight on the left
  static const double _wayTo = 283; // and under the sheet
  static const double _fade = 20;

  /// The way at [x]. The back file crosses the road, passes behind the two
  /// houses next to it, and then in front of the other ones. The front file
  /// passes in front of all houses.
  static Offset _wayAt(double x, {required bool isBack}) {
    if (!isBack) return Offset(x, 330 + _down * x);
    final past = ((x - 72) / 88).clamp(0.0, 1.0);
    return Offset(x, 277 + 13 * past * past * (3 - 2 * past) + _down * x);
  }

  static double _slopeAt(double x, {required bool isBack}) =>
      (_wayAt(x + 1, isBack: isBack) - _wayAt(x - 1, isBack: isBack)).dy / 2;

  /// How far a camel has walked at time [t], and where that brought it.
  static double _walked(double t) => t * _camelSpeed;
  static double _camelX(_Camel camel, double t) =>
      _wayFrom + (camel.x - _wayFrom + _walked(t)) % (_wayTo - _wayFrom);

  /// Where each file crosses the road: the place on its way and on the road.
  static final Map<bool, ({double wayX, double roadS})> _crossings = {
    for (final isBack in const [true, false])
      isBack: _road.crossing(
          _wayAt(_wayFrom, isBack: isBack), _wayAt(72, isBack: isBack))!,
  };

  /// A camel counts as on the road from a few seconds before it gets there, so
  /// that the bus has time to stop or to be gone, until its tail is off it.
  static const double _herdWarn = 64;
  static const double _herdPast = 25;

  static bool _herdOnRoad(double t) {
    const span = _wayTo - _wayFrom;
    for (final camel in _herd) {
      // A camel about to start its way again is already coming, so this goes
      // around the loop.
      var d = (_camelX(camel, t) - _crossings[camel.isBack]!.wayX) % span;
      if (d > span / 2) d -= span;
      if (d > -_herdWarn && d < _herdPast) return true;
    }
    return false;
  }

  List<Widget> _file(double t, {required bool isBack}) {
    final file = [
      for (final (i, camel) in _herd.indexed)
        if (camel.isBack == isBack) (i: i, camel: camel, x: _camelX(camel, t)),
    ]..sort((a, b) => a.x.compareTo(b.x)); // the nearest one last
    return [
      for (final (:i, :camel, :x) in file)
        Positioned.fromRect(
          rect: HerdCamel.rectAt(_wayAt(x, isBack: isBack), width: camel.width),
          child: Opacity(
            opacity:
                (math.min(x - _wayFrom, _wayTo - x) / _fade).clamp(0.0, 1.0),
            child: HerdCamel(
              asset: camel.asset,
              // Every camel starts at another point of its stride.
              strides: i * 0.37 +
                  HerdCamel.stridesAfter(_walked(t), width: camel.width),
              slope: _slopeAt(x, isBack: isBack),
            ),
          ),
        ),
    ];
  }
}

/// The two houses next to the road, once more: the bus and the back file of the
/// herd pass behind them.
class _RoadsideHouses extends CustomClipper<Path> {
  const _RoadsideHouses();

  static const picture = Positioned.fill(
    child: ClipPath(
      clipper: _RoadsideHouses(),
      child: Image(image: _scenePicture, fit: BoxFit.fill),
    ),
  );

  @override
  Path getClip(Size size) => Path()
    ..addPolygon(const [
      Offset(33.7, 307.8),
      Offset(50.7, 317.6),
      Offset(50.7, 330.2),
      Offset(33.7, 340),
      Offset(16.8, 330.2),
      Offset(16.8, 317.6),
    ], true)
    ..addPolygon(const [
      Offset(55.6, 302.2),
      Offset(70.1, 310.6),
      Offset(70.1, 317.6),
      Offset(55.6, 326),
      Offset(41, 317.6),
      Offset(41, 310.6),
    ], true);

  @override
  bool shouldReclip(_RoadsideHouses oldClipper) => false;
}

/// A camel of the herd: its picture, how wide it is, where on the way it
/// starts, and in which of the two files it walks.
typedef _Camel = ({String asset, double width, double x, bool isBack});

class _Sprite {
  final String asset;

  /// Where the image sits in the 390 x 440 scene.
  final Rect rect;

  const _Sprite(this.asset, this.rect);
}

/// A polyline measured by distance, used to drive the bus along the road.
class _RoadPath {
  final List<Offset> points;
  final List<double> _dist;

  _RoadPath(this.points) : _dist = _cumulative(points);

  static List<double> _cumulative(List<Offset> pts) {
    final d = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      d.add(d.last + (pts[i] - pts[i - 1]).distance);
    }
    return d;
  }

  double get length => _dist.last;

  int _segment(double s) {
    var lo = 0, hi = _dist.length - 1;
    while (hi - lo > 1) {
      final mid = (lo + hi) >> 1;
      if (_dist[mid] <= s) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  Offset pointAt(double s) {
    final i = _segment(s.clamp(0.0, length));
    final seg = _dist[i + 1] - _dist[i];
    final f = seg == 0 ? 0.0 : (s - _dist[i]) / seg;
    return Offset(
      lerpDouble(points[i].dx, points[i + 1].dx, f)!,
      lerpDouble(points[i].dy, points[i + 1].dy, f)!,
    );
  }

  /// Heading at distance [s], averaged over about a bus length so the bus
  /// turns softly instead of following every kink of the polyline.
  double angleAt(double s) {
    var dir = Offset.zero;
    for (final half in const [10.0, 18.0, 26.0]) {
      final a = pointAt(math.max(0, s - half));
      final b = pointAt(math.min(length, s + half));
      final d = b - a;
      if (d.distance > 0) dir += d / d.distance;
    }
    return math.atan2(dir.dy, dir.dx);
  }

  /// First place the straight walk from [from] to [to] crosses the road.
  ({double wayX, double roadS})? crossing(Offset from, Offset to) {
    final r = to - from;
    ({double wayX, double roadS})? best;
    for (var i = 0; i + 1 < points.length; i++) {
      final a = points[i];
      final q = points[i + 1] - a;
      final den = r.dx * q.dy - r.dy * q.dx;
      if (den.abs() < 1e-9) continue;
      final w = a - from;
      final tw = (w.dx * q.dy - w.dy * q.dx) / den; // along the walk
      final tr = (w.dx * r.dy - w.dy * r.dx) / den; // along this segment
      if (tw < 0 || tw > 1 || tr < 0 || tr > 1) continue;
      final hit = (
        wayX: from.dx + tw * r.dx,
        roadS: _dist[i] + tr * (_dist[i + 1] - _dist[i]),
      );
      if (best == null || hit.wayX < best.wayX) best = hit;
    }
    return best;
  }

  double distanceNearest(Offset p) {
    var best = 0, bestD = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final d = (points[i] - p).distanceSquared;
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return _dist[best];
  }
}

// ── Scene data (from docs/design/scoutly-login-scene.svg) ──────────────
// Road centre line, from the top right corner to the bottom left corner,
// starting just above the top edge and ending under the login sheet, so the
// bus enters and leaves out of sight.
const List<Offset> _roadPath = [
  Offset(406.8, -32.9),
  Offset(404.4, -30.7),
  Offset(402.2, -28.5),
  Offset(400.2, -26.1),
  Offset(398.4, -23.7),
  Offset(396.7, -21.2),
  Offset(395.2, -18.5),
  Offset(393.9, -15.8),
  Offset(392.6, -13.0),
  Offset(391.6, -10.1),
  Offset(390.7, -7.2),
  Offset(389.9, -4.1),
  Offset(389.2, -1.0),
  Offset(388.7, 2.2),
  Offset(388.2, 5.4),
  Offset(387.7, 8.7),
  Offset(387.5, 12.0),
  Offset(387.2, 15.3),
  Offset(387.0, 18.7),
  Offset(386.8, 22.1),
  Offset(386.7, 25.5),
  Offset(386.5, 29.0),
  Offset(386.4, 32.4),
  Offset(386.2, 35.8),
  Offset(386.0, 39.2),
  Offset(385.8, 42.5),
  Offset(385.5, 45.8),
  Offset(385.2, 49.2),
  Offset(384.7, 52.4),
  Offset(384.2, 55.6),
  Offset(383.6, 58.7),
  Offset(382.8, 61.8),
  Offset(382.0, 64.8),
  Offset(381.0, 67.7),
  Offset(379.8, 70.5),
  Offset(378.6, 73.3),
  Offset(377.1, 76.0),
  Offset(375.5, 78.6),
  Offset(373.8, 81.0),
  Offset(371.8, 83.4),
  Offset(369.7, 85.7),
  Offset(367.5, 87.9),
  Offset(365.0, 90.0),
  Offset(362.3, 92.0),
  Offset(359.6, 93.8),
  Offset(356.6, 95.6),
  Offset(353.4, 97.3),
  Offset(350.1, 98.9),
  Offset(346.6, 100.4),
  Offset(343.0, 101.8),
  Offset(339.2, 103.1),
  Offset(335.2, 104.3),
  Offset(331.2, 105.4),
  Offset(327.0, 106.5),
  Offset(322.7, 107.5),
  Offset(318.3, 108.5),
  Offset(313.8, 109.4),
  Offset(309.2, 110.2),
  Offset(304.5, 111.0),
  Offset(299.8, 111.8),
  Offset(295.0, 112.5),
  Offset(290.2, 113.2),
  Offset(285.3, 114.0),
  Offset(280.5, 114.7),
  Offset(275.6, 115.3),
  Offset(270.8, 116.0),
  Offset(266.0, 116.8),
  Offset(261.2, 117.5),
  Offset(256.5, 118.3),
  Offset(251.9, 119.1),
  Offset(247.3, 120.0),
  Offset(242.9, 120.9),
  Offset(238.5, 121.9),
  Offset(234.2, 123.0),
  Offset(230.1, 124.1),
  Offset(226.1, 125.2),
  Offset(222.3, 126.5),
  Offset(218.6, 127.9),
  Offset(215.0, 129.3),
  Offset(211.6, 130.8),
  Offset(208.4, 132.5),
  Offset(205.3, 134.2),
  Offset(202.4, 136.1),
  Offset(199.7, 138.0),
  Offset(197.2, 140.0),
  Offset(194.8, 142.1),
  Offset(192.6, 144.4),
  Offset(190.6, 146.7),
  Offset(188.8, 149.1),
  Offset(187.1, 151.7),
  Offset(185.6, 154.3),
  Offset(184.2, 157.0),
  Offset(183.0, 159.8),
  Offset(181.9, 162.7),
  Offset(181.0, 165.7),
  Offset(180.2, 168.7),
  Offset(179.5, 171.8),
  Offset(179.0, 175.0),
  Offset(178.5, 178.2),
  Offset(178.1, 181.5),
  Offset(177.8, 184.8),
  Offset(177.5, 188.2),
  Offset(177.3, 191.6),
  Offset(177.2, 194.9),
  Offset(177.0, 198.4),
  Offset(176.9, 201.8),
  Offset(176.7, 205.2),
  Offset(176.6, 208.6),
  Offset(176.4, 212.0),
  Offset(176.1, 215.3),
  Offset(175.9, 218.7),
  Offset(175.5, 222.0),
  Offset(175.1, 225.2),
  Offset(174.6, 228.4),
  Offset(173.9, 231.6),
  Offset(173.2, 234.6),
  Offset(172.4, 237.6),
  Offset(171.3, 240.6),
  Offset(170.2, 243.4),
  Offset(168.9, 246.2),
  Offset(167.5, 248.8),
  Offset(165.9, 251.4),
  Offset(164.2, 253.9),
  Offset(162.2, 256.3),
  Offset(160.1, 258.6),
  Offset(157.9, 260.8),
  Offset(155.4, 262.9),
  Offset(152.8, 264.8),
  Offset(150.0, 266.7),
  Offset(147.0, 268.5),
  Offset(143.9, 270.2),
  Offset(140.5, 271.8),
  Offset(137.1, 273.3),
  Offset(133.4, 274.7),
  Offset(129.7, 275.9),
  Offset(125.7, 277.2),
  Offset(121.7, 278.4),
  Offset(117.5, 279.4),
  Offset(113.2, 280.4),
  Offset(108.7, 281.4),
  Offset(104.2, 282.3),
  Offset(99.7, 283.2),
  Offset(95.0, 283.9),
  Offset(90.2, 284.7),
  Offset(85.5, 285.4),
  Offset(80.7, 286.2),
  Offset(75.8, 286.9),
  Offset(71.0, 287.6),
  Offset(66.1, 288.3),
  Offset(61.3, 289.0),
  Offset(56.5, 289.7),
  Offset(51.7, 290.5),
  Offset(47.0, 291.2),
  Offset(42.4, 292.0),
  Offset(37.8, 292.9),
  Offset(33.3, 293.8),
  Offset(29.0, 294.8),
  Offset(24.7, 295.9),
  Offset(20.6, 296.9),
  Offset(16.6, 298.2),
  Offset(12.7, 299.4),
  Offset(9.0, 300.8),
  Offset(5.4, 302.2),
  Offset(2.0, 303.7),
  Offset(-1.2, 305.4),
  Offset(-4.3, 307.1),
  Offset(-7.2, 308.9),
  Offset(-9.9, 310.9),
  Offset(-12.4, 312.9),
  Offset(-14.8, 315.0),
  Offset(-17.0, 317.2),
  Offset(-19.0, 319.6),
  Offset(-20.8, 322.0),
  Offset(-22.5, 324.5),
  Offset(-24.1, 327.2),
  Offset(-25.4, 329.9),
  Offset(-26.6, 332.7),
  Offset(-27.7, 335.6),
  Offset(-28.6, 338.5),
  Offset(-29.4, 341.6),
  Offset(-30.1, 344.7),
  Offset(-30.7, 347.8),
  Offset(-31.2, 351.1),
  Offset(-31.6, 354.3),
  Offset(-31.9, 357.6),
  Offset(-32.1, 361.0),
  Offset(-32.4, 364.4),
  Offset(-32.5, 367.8),
  Offset(-32.7, 371.1),
  Offset(-32.8, 374.6),
  Offset(-33.0, 378.0),
  Offset(-33.1, 381.4),
  Offset(-33.3, 384.8),
  Offset(-33.5, 388.2),
  Offset(-33.8, 391.5),
  Offset(-34.1, 394.8),
];

const _busSprite = _Sprite(
    'assets/images/auth_bus.png', Rect.fromLTRB(170.33, 82.33, 259.33, 159.00));

const _scenePicture = AssetImage('assets/images/auth_scene.png');

const List<_Camel> _herd = [
  (asset: 'assets/images/auth_camel_0.png', width: 29.33, x: 100, isBack: true),
  (asset: 'assets/images/auth_camel_1.png', width: 31.67, x: 137, isBack: true),
  (asset: 'assets/images/auth_camel_2.png', width: 29.33, x: 175, isBack: true),
  (asset: 'assets/images/auth_camel_3.png', width: 29.33, x: 78, isBack: false),
  (asset: 'assets/images/auth_camel_4.png', width: 30.33, x: 212, isBack: true),
  // The calf.
  (
    asset: 'assets/images/auth_camel_5.png',
    width: 18.33,
    x: 119,
    isBack: false
  ),
  (
    asset: 'assets/images/auth_camel_6.png',
    width: 29.33,
    x: 156,
    isBack: false
  ),
];

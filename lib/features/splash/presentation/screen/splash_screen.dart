import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import '../../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../features/favorites/logic/favorites_controller.dart';
import '../../../../features/notifications/logic/notifications_store.dart';
import '../../../../features/price_alerts/logic/price_alerts_store.dart';
import '../../../../global_widgets/app_logo.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../routes/app_routes.dart';
import '../../../../core/services/user_settings_sync.dart';
import '../../../onboarding/presentation/screens/onboarding_screen.dart';
import '../../../../core/motion/device_tilt.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  /// Oasis grows in, palms sway, camels walk, words in: crisp 1.8s intro.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  /// The scene fades out before the next screen fades in.
  late final AnimationController _outro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );

  final Completer<void> _introDone = Completer<void>();
  bool _still = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_still) {
      _intro.value = 1;
      Future<void>.delayed(const Duration(milliseconds: 500), () {
        if (!_introDone.isCompleted) _introDone.complete();
      });
    } else {
      // Preload camel assets in parallel without blocking the first splash frame.
      for (final c in _herd) {
        unawaited(
          precacheImage(AssetImage(c.asset), context)
              .catchError((Object _) {}),
        );
      }
      _intro.forward().whenComplete(() {
        if (!_introDone.isCompleted) _introDone.complete();
      });
    }
    _init();
  }

  @override
  void dispose() {
    _intro.dispose();
    _outro.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (!_still && mounted) await _outro.forward();
  }

  Future<void> _init() async {
    if (kIsWeb) {
      final requestedRoute = Uri.base.fragment;
      if (const {
        AppRoutes.auth,
        AppRoutes.register,
        AppRoutes.forgotPassword,
        AppRoutes.verifyCode,
      }.contains(requestedRoute)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.pushReplacementNamed(context, requestedRoute);
        });
        return;
      }
    }

    // الشاشة تبقى حتى تنتهي الحركة (ثلاث ثوانٍ تقريباً) أو حتى يكتمل
    // التحميل، أيهما أطول.
    final results = await Future.wait<Object>([
      _introDone.future.then((_) => true),
      _restoreSessionSafely(),
      _readOnboardingSafely(),
    ]);

    if (!mounted) return;
    final hasSession = results[1] as bool;
    final hasSeenOnboarding = results[2] as bool;

    if (hasSession) {
      // في main() حمّلنا المفضلة قبل ما نعرف مين المستخدم (كانت لسه
      // 'guest'). دلوقتي عرفنا هويته بعد استعادة الجلسة، فنعيد التحميل
      // ببيانات حسابه هو بالذات.
      await _loadUserScopedStoresSafely();
      if (!mounted) return;
      await _leave();
      if (!mounted) return;
      final user = ApiService.instance.currentUser;
      final destination = user?.isAdmin == true
          ? AppRoutes.adminDashboard
          : user?.isPartner == true
              ? AppRoutes.partnerDashboard
              : AppRoutes.home;
      Navigator.pushReplacementNamed(context, destination);
      return;
    }
    await _leave();
    if (!mounted) return;
    if (!hasSeenOnboarding) {
      Navigator.pushReplacementNamed(context, AppRoutes.onboarding);
    } else {
      Navigator.pushReplacementNamed(context, AppRoutes.auth);
    }
  }

  Future<bool> _restoreSessionSafely() async {
    try {
      return await ApiService.instance
          .restoreSession()
          .timeout(const Duration(seconds: 8),
              onTimeout: ApiService.instance.restoreSavedUser);
    } catch (error) {
      debugPrint('Session restoration was skipped: $error');
      return false;
    }
  }

  Future<bool> _readOnboardingSafely() async {
    try {
      return await SharedPreferences.getInstance()
          .then((prefs) => prefs.getBool(OnboardingScreen.seenKey) ?? false)
          .timeout(const Duration(seconds: 4), onTimeout: () => false);
    } catch (error) {
      debugPrint('Onboarding state was unavailable: $error');
      return false;
    }
  }

  Future<void> _loadUserScopedStoresSafely() async {
    await Future.wait([
      _runOptionalLoad('favorites', FavoritesController.instance.load),
      _runOptionalLoad('notifications', NotificationsStore.instance.load),
      _runOptionalLoad('price alerts', PriceAlertsStore.instance.load),
      _runOptionalLoad('settings', UserSettingsSync.instance.pullAndApply),
    ]);
  }

  Future<void> _runOptionalLoad(
    String service,
    Future<void> Function() load,
  ) async {
    try {
      await load().timeout(const Duration(seconds: 5));
    } catch (error) {
      debugPrint('Loading $service was skipped during startup: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final fadeOut = Tween<double>(begin: 1, end: 0).animate(_outro);
    return Scaffold(
      backgroundColor:
          AppColors.sand, // ground colour, behind the painted scene
      body: FadeTransition(
        opacity: fadeOut,
        child: AnimatedBuilder(
          animation: _intro,
          builder: (context, _) => _SplashScene(progress: _intro.value),
        ),
      ),
    );
  }
}

/// A desert oasis seen at eye level: sky and dunes on the horizon, a pool
/// with a wandering shoreline, palms whose fronds sway in the wind, and a
/// camel herd walking across in front. The Scoutly name sits in the sky.
class _SplashScene extends StatelessWidget {
  final double progress;

  const _SplashScene({required this.progress});

  static const double seconds = 1.8; // length of the intro

  static double _part(double t, double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final t = progress * seconds;
    final words = 0.25 + 0.75 * _part(progress, 0.0, 0.28, Curves.easeOutCubic);
    final tagline =
        0.2 + 0.8 * _part(progress, 0.05, 0.34, Curves.easeOutCubic);
    final pool = 0.2 + 0.8 * _part(progress, 0.0, 0.35, Curves.easeOutCubic);
    final grow = 0.15 + 0.85 * _part(progress, 0.0, 0.42, Curves.easeOutBack);

    return TiltBuilder(
        builder: (context, tilt, _) => LayoutBuilder(builder: (context, box) {
              final view = _View(box.biggest, tilt);
              final camels = [
                for (var i = 0; i < _herd.length; i++)
                  _camel(view, _herd[i], i, t),
              ]..sort((a, b) => a.y.compareTo(b.y));
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter:
                          _LandscapePainter(view, pool, grow, t, near: false),
                    ),
                  ),
                  for (final c in camels) c.w,
                  Positioned.fill(
                    child: CustomPaint(
                      painter:
                          _LandscapePainter(view, pool, grow, t, near: true),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    // The badge (64) and its gap (12) sit above the name.
                    top: math.max(
                      MediaQuery.paddingOf(context).top + 8,
                      box.maxHeight * 0.15 - 76,
                    ),
                    child: Column(
                      children: [
                        Opacity(
                          opacity: words,
                          child: Transform.translate(
                            offset: Offset(0, 14 * (1 - words)),
                            child: Column(
                              children: [
                                const AppLogo(size: 64),
                                const SizedBox(height: 12),
                                Text(
                                  'Scoutly',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: AppColors.primary,
                                    fontSize: 40,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Opacity(
                          opacity: tagline,
                          child: Text(
                            AppLocalizations.of(context).splashTagline,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }));
  }
}

/// Scene units are 390 wide; y is measured down from the horizon, which
/// sits a little below the middle of the screen.
///
/// [tilt] (from the accelerometer) shifts things by depth: the far dunes
/// barely move, the near palms move most, so tilting the phone gives a
/// gentle sense of looking around the oasis.
class _View {
  final Size size;
  final Offset tilt;
  final double s;
  final double horizon;

  _View(this.size, [this.tilt = Offset.zero])
      : s = size.width / 390,
        horizon = size.height * 0.46;

  /// Largest parallax shift, for the nearest things, in scene units.
  static const double _reach = 16;

  Offset p(double x, double y) {
    final depth = y <= 0 ? 0.12 : (y / 300).clamp(0.2, 1.15);
    final shift = tilt * (-_reach * depth);
    return Offset((x + shift.dx) * s, horizon + (y + shift.dy * 0.5) * s);
  }
}

/// Palm trees, from the far side of the pool to the viewer's shoulders.
/// `y` below the horizon sets depth; `scale` is the palm's size there.
const List<({double x, double y, double scale})> _palms = [
  (x: 92, y: 30, scale: 0.55),
  (x: 128, y: 26, scale: 0.7),
  (x: 246, y: 27, scale: 0.62),
  (x: 290, y: 31, scale: 0.78),
  (x: 322, y: 34, scale: 0.5),
  (x: 48, y: 62, scale: 1.0),
  (x: 352, y: 66, scale: 1.1),
  // Near palms framing the view.
  (x: -8, y: 330, scale: 3.1),
  (x: 372, y: 290, scale: 2.3),
];

/// Palms at or beyond this depth are drawn behind the camels.
const double _herdDepth = 260;

/// Camel herd walking across in front of the pool. It is already on the move
/// when the splash opens, and the rear camels walk in from the left edge.
/// Image, size in the sign-in scene, and where each one's feet start (x,
/// depth below horizon).
const List<({String asset, Size size, Offset feet})> _herd = [
  (
    asset: 'assets/images/auth_camel_3.png',
    size: Size(29.33, 37.33),
    feet: Offset(-46, 202)
  ),
  (
    asset: 'assets/images/auth_camel_0.png',
    size: Size(29.33, 37.33),
    feet: Offset(4, 192)
  ),
  (
    asset: 'assets/images/auth_camel_5.png',
    size: Size(18.33, 23.33),
    feet: Offset(38, 210)
  ),
  (
    asset: 'assets/images/auth_camel_1.png',
    size: Size(31.67, 40.33),
    feet: Offset(64, 198)
  ),
  (
    asset: 'assets/images/auth_camel_6.png',
    size: Size(29.33, 37.33),
    feet: Offset(110, 212)
  ),
  (
    asset: 'assets/images/auth_camel_2.png',
    size: Size(29.33, 37.33),
    feet: Offset(136, 190)
  ),
  (
    asset: 'assets/images/auth_camel_4.png',
    size: Size(30.33, 38.67),
    feet: Offset(182, 204)
  ),
];

/// Camels grow with nearness: this size at the herd's depth.
const double _camelScale = 1.9;

({double y, Widget w}) _camel(
  _View v,
  ({String asset, Size size, Offset feet}) c,
  int i,
  double seconds,
) {
  const pace = 22.0; // scene units per second, left to right
  final depthScale = _camelScale * (0.75 + c.feet.dy / 600);
  final x = c.feet.dx + pace * seconds;
  final bob = -1.3 * math.sin(seconds * 6 + i * 1.7).abs();
  final feet = v.p(x, c.feet.dy + bob);
  final size = c.size * depthScale * v.s;
  return (
    y: c.feet.dy,
    w: Positioned(
      left: feet.dx - size.width / 2,
      top: feet.dy - size.height + 4 * v.s,
      width: size.width,
      height: size.height,
      child: Image(
        image: AssetImage(c.asset),
        fit: BoxFit.fill,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    ),
  );
}

class _LandscapePainter extends CustomPainter {
  final _View v;
  final double pool;
  final double grow;
  final double seconds;

  /// Paints only the near palms (in front of the camels) when true, and
  /// everything else when false.
  final bool near;

  _LandscapePainter(this.v, this.pool, this.grow, this.seconds,
      {required this.near});

  static const _skyTop = Color(0xFFCFE6E4);
  static const _skyLow = Color(0xFFF8EED6);
  static const _sun = Color(0xFFF6DA92);
  static const _duneFar = Color(0xFFE3CF9E);
  static const _duneMid = Color(0xFFDCC48C);
  static const _ground = Color(0xFFEEE0BC);
  static const _groundNear = Color(0xFFE5D2A4);
  static const _grass = Color(0xFFA9C784);
  static const _grassDark = Color(0xFF8DB36E);
  static const _bank = Color(0xFFDCC690);
  static const _waterFar = Color(0xFFA9DAD8);
  static const _waterNear = Color(0xFF5FA9B7);
  static const _shine = Color(0xFFF8F4E8);

  @override
  void paint(Canvas canvas, Size size) {
    if (!near) {
      _paintLand(canvas, size);
      _paintPool(canvas);
    }
    final palms = [
      for (var i = 0; i < _palms.length; i++)
        if ((_palms[i].y >= _herdDepth) == near) i,
    ]..sort((a, b) => _palms[a].y.compareTo(_palms[b].y));
    for (final i in palms) {
      final p = _palms[i];
      _paintPalm(
        canvas,
        v.p(p.x, p.y),
        p.scale * v.s,
        _stagger(grow, i, _palms.length),
        phase: i * 1.3,
      );
    }
  }

  void _paintLand(Canvas canvas, Size size) {
    final h = v.horizon;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, h + 1),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_skyTop, _skyLow],
        ).createShader(Rect.fromLTWH(0, 0, size.width, h)),
    );
    canvas.drawCircle(v.p(285, -38), 30 * v.s, Paint()..color = _sun);

    Path dunes(List<Offset> pts, double baseY) {
      final path = Path()..moveTo(v.p(-20, baseY).dx, v.p(-20, baseY).dy);
      for (var i = 0; i < pts.length - 1; i++) {
        final a = v.p(pts[i].dx, pts[i].dy);
        final b = v.p(pts[i + 1].dx, pts[i + 1].dy);
        final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
        if (i == 0) path.lineTo(a.dx, a.dy);
        path.quadraticBezierTo(a.dx, a.dy, mid.dx, mid.dy);
      }
      final last = v.p(pts.last.dx, pts.last.dy);
      path
        ..lineTo(last.dx, last.dy)
        ..lineTo(v.p(410, baseY).dx, v.p(410, baseY).dy)
        ..close();
      return path;
    }

    canvas.drawPath(
      dunes(const [
        Offset(-20, -14),
        Offset(40, -30),
        Offset(110, -16),
        Offset(170, -8),
        Offset(230, -26),
        Offset(300, -40),
        Offset(360, -22),
        Offset(410, -12),
      ], 2),
      Paint()..color = _duneFar,
    );
    canvas.drawPath(
      dunes(const [
        Offset(-20, -4),
        Offset(50, -14),
        Offset(120, -2),
        Offset(200, -10),
        Offset(270, 0),
        Offset(340, -12),
        Offset(410, -4),
      ], 4),
      Paint()..color = _duneMid,
    );

    final groundRect = Rect.fromLTRB(0, h, size.width, size.height);
    canvas.drawRect(
      groundRect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_ground, _groundNear],
        ).createShader(groundRect),
    );

    // A few wind lines drifting across the sand.
    final wind = Paint()
      ..color = _shine.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4 * v.s
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 4; k++) {
      final y = 105.0 + k * 52;
      final x = ((seconds * 30 + k * 97) % 520) - 80;
      final a = v.p(x, y), b = v.p(x + 34 + k * 6, y - 2);
      canvas.drawLine(a, b, wind);
    }
  }

  /// Smooth closed shape through [pts] (scene units).
  Path _blob(List<Offset> pts, {double grow = 1, Offset centre = Offset.zero}) {
    Offset at(int i) {
      final q = pts[i % pts.length];
      return v.p(centre.dx + (q.dx - centre.dx) * grow,
          centre.dy + (q.dy - centre.dy) * grow);
    }

    final path = Path();
    for (var i = 0; i < pts.length; i++) {
      final a = at(i), b = at(i + 1);
      final mid = Offset((a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      if (i == 0) {
        final prev = at(pts.length - 1);
        final start = Offset((prev.dx + a.dx) / 2, (prev.dy + a.dy) / 2);
        path.moveTo(start.dx, start.dy);
      }
      path.quadraticBezierTo(a.dx, a.dy, mid.dx, mid.dy);
    }
    return path..close();
  }

  // Wandering shoreline, wide and shallow because it is seen from the side.
  static const _shore = [
    Offset(70, 52),
    Offset(98, 40),
    Offset(140, 44),
    Offset(176, 36),
    Offset(222, 42),
    Offset(262, 36),
    Offset(306, 46),
    Offset(334, 58),
    Offset(316, 72),
    Offset(270, 70),
    Offset(232, 82),
    Offset(184, 76),
    Offset(140, 84),
    Offset(100, 74),
  ];
  static const _grassEdge = [
    Offset(28, 54),
    Offset(70, 28),
    Offset(130, 30),
    Offset(190, 24),
    Offset(250, 28),
    Offset(312, 30),
    Offset(372, 52),
    Offset(360, 82),
    Offset(300, 90),
    Offset(236, 102),
    Offset(170, 96),
    Offset(110, 104),
    Offset(52, 88),
  ];

  void _paintPool(Canvas canvas) {
    if (pool <= 0) return;
    const centre = Offset(200, 60);
    final a = pool.clamp(0.0, 1.0);
    final g = 0.7 + 0.3 * pool;
    canvas.drawPath(_blob(_grassEdge, grow: g, centre: centre),
        Paint()..color = _grass.withValues(alpha: a));
    canvas.drawPath(
        _blob(_grassEdge, grow: g * 0.93, centre: centre.translate(0, 4)),
        Paint()..color = _grassDark.withValues(alpha: a * 0.6));
    canvas.drawPath(_blob(_shore, grow: g * 1.06, centre: centre),
        Paint()..color = _bank.withValues(alpha: a));
    final water = _blob(_shore, grow: g, centre: centre);
    final bounds = water.getBounds();
    canvas.drawPath(
      water,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _waterFar.withValues(alpha: a),
            _waterNear.withValues(alpha: a),
          ],
        ).createShader(bounds),
    );

    // Sun glints sliding gently on the water.
    canvas.save();
    canvas.clipPath(water);
    final glint = Paint()
      ..color = _shine.withValues(alpha: 0.7 * a)
      ..strokeWidth = 1.6 * v.s
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 6; k++) {
      final y = 46.0 + k * 6;
      final drift = math.sin(seconds * 1.6 + k * 1.9) * 10;
      final x = 120.0 + (k * 53) % 170 + drift;
      final len = 12.0 + (k % 3) * 8;
      canvas.drawLine(v.p(x, y), v.p(x + len, y), glint);
    }
    canvas.restore();
  }

  static const _shadow = Color(0x2E8A6A2E);
  static const _trunk = Color(0xFF8A6A3E);
  static const _trunkRing = Color(0xFF6F5430);
  static const _leafDark = Color(0xFF3B7D52);
  static const _leafLight = Color(0xFF4E9360);
  static const _dates = Color(0xFFC2702C);

  /// A date palm seen from the side; fronds sway in the wind.
  void _paintPalm(Canvas canvas, Offset foot, double scale, double grow,
      {required double phase}) {
    if (grow <= 0) return;
    final alpha = grow.clamp(0.0, 1.0);
    canvas.save();
    canvas.translate(foot.dx, foot.dy);
    canvas.scale(scale * (0.4 + 0.6 * grow));

    final gust = math.sin(seconds * 2.0 + phase);
    final lean = 3 * gust;

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(4, 0), width: 34, height: 6),
      Paint()..color = _shadow.withValues(alpha: 0.18 * alpha),
    );

    // Trunk: slightly curved and tapered, with ring marks.
    final crown = Offset(7 + lean, -66);
    final ctrl = Offset(-3 + lean * 0.3, -34);
    Offset along(double f) {
      final u = 1 - f;
      return Offset(
        u * u * 0 + 2 * u * f * ctrl.dx + f * f * crown.dx,
        u * u * 0 + 2 * u * f * ctrl.dy + f * f * crown.dy,
      );
    }

    final trunk = Path();
    const steps = 12;
    for (var k = 0; k <= steps; k++) {
      final f = k / steps;
      final c = along(f);
      final w = 3.6 - 1.6 * f;
      k == 0 ? trunk.moveTo(c.dx - w, c.dy) : trunk.lineTo(c.dx - w, c.dy);
    }
    for (var k = steps; k >= 0; k--) {
      final f = k / steps;
      final c = along(f);
      final w = 3.6 - 1.6 * f;
      trunk.lineTo(c.dx + w, c.dy);
    }
    trunk.close();
    canvas.drawPath(trunk, Paint()..color = _trunk.withValues(alpha: alpha));
    final ring = Paint()
      ..color = _trunkRing.withValues(alpha: 0.55 * alpha)
      ..strokeWidth = 0.9;
    for (var k = 1; k < 10; k++) {
      final f = k / 10;
      final c = along(f);
      final w = 3.4 - 1.6 * f;
      canvas.drawLine(c.translate(-w, 0.6), c.translate(w, -0.6), ring);
    }

    // Fronds: a fan that arches over and droops, back ones darker.
    const fronds = [
      (-168.0, 30.0, 0),
      (-140.0, 34.0, 1),
      (-112.0, 30.0, 0),
      (-82.0, 26.0, 1),
      (-55.0, 32.0, 0),
      (-28.0, 34.0, 1),
      (-6.0, 30.0, 0),
      (-188.0, 26.0, 1),
      (14.0, 26.0, 0),
    ];
    for (var k = 0; k < fronds.length; k++) {
      final (deg, length, shade) = fronds[k];
      final sway =
          0.14 * math.sin(seconds * 3.6 + phase + k * 0.8) + 0.1 * gust;
      final angle = deg * math.pi / 180 + sway;
      final dir = Offset(math.cos(angle), math.sin(angle));
      final tip = crown + dir * length + Offset(0, length * 0.32);
      final normal = Offset(-dir.dy, dir.dx);
      final mid = crown + dir * (length * 0.55) - Offset(0, length * 0.12);
      final leaf = Path()
        ..moveTo(crown.dx, crown.dy)
        ..quadraticBezierTo(
            mid.dx + normal.dx * 4, mid.dy + normal.dy * 4, tip.dx, tip.dy)
        ..quadraticBezierTo(
            mid.dx - normal.dx * 2, mid.dy - normal.dy * 2, crown.dx, crown.dy)
        ..close();
      canvas.drawPath(
        leaf,
        Paint()
          ..color =
              (shade == 0 ? _leafDark : _leafLight).withValues(alpha: alpha),
      );
    }
    final datesPaint = Paint()..color = _dates.withValues(alpha: alpha);
    canvas.drawCircle(crown.translate(-3, 4), 2.4, datesPaint);
    canvas.drawCircle(crown.translate(1.5, 5), 2.2, datesPaint);
    canvas.drawCircle(crown.translate(4, 3), 2.0, datesPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LandscapePainter old) =>
      old.seconds != seconds ||
      old.pool != pool ||
      old.grow != grow ||
      old.v.size != v.size ||
      old.v.tilt != v.tilt;
}

/// Each palm springs up a little after the one before it.
double _stagger(double t, int i, int count) =>
    ((t * (count + 2) - i) / 3).clamp(0.0, 1.0);

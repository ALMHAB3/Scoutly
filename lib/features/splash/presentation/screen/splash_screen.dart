import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PathMetric;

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
import '../../../../l10n/app_localizations.dart';
import '../../../../routes/app_routes.dart';
import '../../../../core/services/user_settings_sync.dart';
import '../../../onboarding/presentation/screens/onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  /// Road drawn in, bus across it, words in: about two seconds.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  );

  /// Words and road fade out before the next screen fades in.
  late final AnimationController _outro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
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
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (!_introDone.isCompleted) _introDone.complete();
      });
    } else {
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
        AppRoutes.resetPassword,
      }.contains(requestedRoute)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.pushReplacementNamed(context, requestedRoute);
        });
        return;
      }
    }

    // الشاشة تبقى حتى تنتهي الحركة (ثانيتان تقريباً) أو حتى يكتمل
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
          .timeout(const Duration(seconds: 8), onTimeout: () => false);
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
      backgroundColor: AppColors.sand,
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

/// Sand background, the Scoutly name, and a winding road the yellow bus
/// drives along: the same road and bus as the sign-in scene that follows.
class _SplashScene extends StatelessWidget {
  final double progress;

  const _SplashScene({required this.progress});

  static double _part(double t, double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final words = _part(progress, 0.10, 0.45, Curves.easeOutCubic);
    final tagline = _part(progress, 0.22, 0.55, Curves.easeOutCubic);
    return SafeArea(
      child: Column(
        children: [
          const Spacer(flex: 2),
          Opacity(
            opacity: words,
            child: Transform.translate(
              offset: Offset(0, 14 * (1 - words)),
              child: Text(
                'Scoutly',
                style: GoogleFonts.plusJakartaSans(
                  color: AppColors.primary,
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                ),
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
          const SizedBox(height: 28),
          Flexible(
            flex: 8,
            child: FittedBox(
              child: SizedBox.fromSize(
                size: _SplashRoad.box,
                child: ClipRect(child: _SplashRoad(progress: progress)),
              ),
            ),
          ),
          const Spacer(flex: 3),
        ],
      ),
    );
  }
}

class _SplashRoad extends StatelessWidget {
  final double progress;

  const _SplashRoad({required this.progress});

  static const Size box = Size(390, 350);

  /// S-shaped road from beyond the top right corner to beyond the left edge,
  /// in the same direction the bus faces in the artwork.
  static final Path path = Path()
    ..moveTo(480, 40)
    ..cubicTo(380, 30, 330, 50, 290, 100)
    ..cubicTo(250, 150, 240, 170, 195, 180)
    ..cubicTo(140, 192, 100, 160, 60, 200)
    ..cubicTo(30, 230, 0, 270, -90, 280);
  static final PathMetric metric = path.computeMetrics().first;

  // Bus image as cut from the sign-in scene (assets/images/auth_bus.png).
  static const Size busSize = Size(89, 76.67);
  static const Offset busAnchor = Offset(44.67, 46.97); // wheels on the road
  static const double busBaseAngle = 156.755 * math.pi / 180;
  static const double busSteer = 0.45;

  @override
  Widget build(BuildContext context) {
    final road = _SplashScene._part(progress, 0.0, 0.55, Curves.easeOutCubic);
    final drive = _SplashScene._part(progress, 0.18, 1.0, Curves.easeInOutSine);
    final tangent = metric.getTangentForOffset(metric.length * drive)!;
    final heading = math.atan2(tangent.vector.dy, tangent.vector.dx);
    // Wrap to (-pi, pi] so a heading just past "due left" doesn't spin the
    // bus the long way round.
    var diff = heading - busBaseAngle;
    while (diff > math.pi) {
      diff -= 2 * math.pi;
    }
    while (diff <= -math.pi) {
      diff += 2 * math.pi;
    }
    final turn = diff * busSteer;
    final p = tangent.position;
    final grow = _SplashScene._part(progress, 0.12, 0.6, Curves.easeOutBack);
    final herdIn = _SplashScene._part(progress, 0.25, 0.6, Curves.easeOut);
    final scenery = <({double y, Widget w})>[
      for (var i = 0; i < _palms.length; i++)
        _palm(_palms[i], _stagger(grow, i, _palms.length)),
      for (var i = 0; i < _herd.length; i++) _camel(_herd[i], i, herdIn),
    ]..sort((a, b) => a.y.compareTo(b.y));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(painter: _RoadPainter(road)),
        ),
        for (final item in scenery) item.w,
        if (drive > 0 && drive < 1)
          Positioned(
            left: p.dx - busAnchor.dx,
            top: p.dy - busAnchor.dy,
            width: busSize.width,
            height: busSize.height,
            child: Transform(
              transform: Matrix4.identity()
                ..translateByDouble(busAnchor.dx, busAnchor.dy, 0, 1)
                ..rotateZ(turn)
                ..translateByDouble(-busAnchor.dx, -busAnchor.dy, 0, 1),
              child: const Image(
                image: AssetImage('assets/images/auth_bus.png'),
                fit: BoxFit.fill,
              ),
            ),
          ),
      ],
    );
  }
}

/// Palm trees along the road: base point (foot of the trunk) and size.
const List<({Offset base, double scale})> _palms = [
  (base: Offset(42, 150), scale: 1.45),
  (base: Offset(96, 122), scale: 1.15),
  (base: Offset(150, 100), scale: 1.55),
  (base: Offset(232, 82), scale: 1.1),
  (base: Offset(318, 176), scale: 1.4),
  (base: Offset(368, 200), scale: 1.15),
];

/// Camel herd below the road, walking down and to the right: the camel
/// images from the sign-in scene and where each one's feet are.
const List<({String asset, Size size, Offset feet})> _herd = [
  (
    asset: 'assets/images/auth_camel_0.png',
    size: Size(29.33, 37.33),
    feet: Offset(165, 269)
  ),
  (
    asset: 'assets/images/auth_camel_1.png',
    size: Size(31.67, 40.33),
    feet: Offset(217, 282)
  ),
  (
    asset: 'assets/images/auth_camel_3.png',
    size: Size(29.33, 37.33),
    feet: Offset(129, 299)
  ),
  (
    asset: 'assets/images/auth_camel_2.png',
    size: Size(29.33, 37.33),
    feet: Offset(269, 296)
  ),
  (
    asset: 'assets/images/auth_camel_5.png',
    size: Size(18.33, 23.33),
    feet: Offset(199, 319)
  ),
  (
    asset: 'assets/images/auth_camel_6.png',
    size: Size(29.33, 37.33),
    feet: Offset(241, 336)
  ),
  (
    asset: 'assets/images/auth_camel_4.png',
    size: Size(30.33, 38.67),
    feet: Offset(321, 324)
  ),
];

/// Each palm springs up a little after the one before it.
double _stagger(double t, int i, int count) =>
    ((t * (count + 2) - i) / 3).clamp(0.0, 1.0);

/// The herd is drawn a little larger than in the sign-in scene.
const double _camelScale = 1.3;

// Palm image from the sign-in scene (assets/images/auth_palm.png).
const Size _palmSize = Size(26.33, 39.67);
const Offset _palmFoot = Offset(14.8, 34.3);

({double y, Widget w}) _palm(({Offset base, double scale}) p, double grow) {
  final size = _palmSize * p.scale;
  final foot = _palmFoot * p.scale;
  return (
    y: p.base.dy,
    w: Positioned(
      left: p.base.dx - foot.dx,
      top: p.base.dy - foot.dy,
      width: size.width,
      height: size.height,
      child: Opacity(
        opacity: grow.clamp(0.0, 1.0),
        child: Transform.scale(
          scale: 0.4 + 0.6 * grow,
          alignment: Alignment(
            foot.dx / size.width * 2 - 1,
            foot.dy / size.height * 2 - 1,
          ),
          child: const Image(
            image: AssetImage('assets/images/auth_palm.png'),
            fit: BoxFit.fill,
          ),
        ),
      ),
    ),
  );
}

({double y, Widget w}) _camel(
  ({String asset, Size size, Offset feet}) c,
  int i,
  double shown,
) {
  // The herd walks a short way down the slope while the splash plays.
  const step = Offset(0.887, 0.461);
  final walked = step * (22 * shown - 22);
  final bob = -0.8 * math.sin(shown * 18 + i * 1.7).abs();
  final feet = c.feet + walked;
  final size = c.size * _camelScale;
  return (
    y: feet.dy,
    w: Positioned(
      left: feet.dx - size.width / 2,
      top: feet.dy - size.height + 4 + bob,
      width: size.width,
      height: size.height,
      child: Opacity(
        opacity: shown,
        child: Image(image: AssetImage(c.asset), fit: BoxFit.fill),
      ),
    ),
  );
}

class _RoadPainter extends CustomPainter {
  /// Share of the road drawn so far, from the top right end.
  final double drawn;

  _RoadPainter(this.drawn);

  // Road colours from the sign-in scene.
  static const _verge = Color(0xFFDEC896);
  static const _shadow = Color(0xFF2E3038);
  static const _asphalt = Color(0xFF454851);
  static const _edge = Color(0xFF6B6E78);
  static const _dash = Color(0xFFF6E6BC);

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0) return;
    final metric = _SplashRoad.metric;
    final shown = metric.extractPath(0, metric.length * drawn);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.butt;
    canvas.drawPath(shown, stroke(_verge, 58));
    canvas.save();
    canvas.translate(0, 4);
    canvas.drawPath(shown, stroke(_shadow, 46));
    canvas.restore();
    canvas.drawPath(shown, stroke(_edge, 46));
    canvas.drawPath(shown, stroke(_asphalt, 43));
    const dash = 11.0, gap = 9.0;
    final end = metric.length * drawn;
    final dashes = Paint()
      ..color = _dash
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (var d = 4.0; d < end; d += dash + gap) {
      canvas.drawPath(metric.extractPath(d, math.min(d + dash, end)), dashes);
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.drawn != drawn;
}

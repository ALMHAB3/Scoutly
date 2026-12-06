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
  /// Oasis grows in, palms sway, camels walk, words in: about three seconds.
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  /// The scene fades out before the next screen fades in.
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

/// Sand background, the Scoutly name, and a desert oasis: a pool ringed by
/// palms whose fronds sway in the wind, and a camel herd walking past.
class _SplashScene extends StatelessWidget {
  final double progress;

  const _SplashScene({required this.progress});

  static double _part(double t, double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final words = _part(progress, 0.06, 0.28, Curves.easeOutCubic);
    final tagline = _part(progress, 0.14, 0.34, Curves.easeOutCubic);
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
          const SizedBox(height: 20),
          Flexible(
            flex: 8,
            child: FittedBox(
              child: SizedBox.fromSize(
                size: _Oasis.box,
                child: ClipRect(child: _Oasis(progress: progress)),
              ),
            ),
          ),
          const Spacer(flex: 3),
        ],
      ),
    );
  }
}

class _Oasis extends StatelessWidget {
  final double progress;

  const _Oasis({required this.progress});

  static const Size box = Size(390, 340);
  static const double seconds = 3.2; // length of the intro

  @override
  Widget build(BuildContext context) {
    final t = progress * seconds;
    final pool = _SplashScene._part(progress, 0.0, 0.3, Curves.easeOutCubic);
    final grow = _SplashScene._part(progress, 0.06, 0.42, Curves.easeOutBack);
    final herdIn = _SplashScene._part(progress, 0.1, 0.3, Curves.easeOut);
    final scenery = <({double y, Widget w})>[
      for (var i = 0; i < _palms.length; i++)
        (
          y: _palms[i].base.dy,
          w: Positioned.fill(
            child: CustomPaint(
              painter: _PalmPainter(
                base: _palms[i].base,
                scale: _palms[i].scale,
                grow: _stagger(grow, i, _palms.length),
                seconds: t,
                phase: i * 1.3,
              ),
            ),
          ),
        ),
      for (var i = 0; i < _herd.length; i++) _camel(_herd[i], i, herdIn, t),
    ]..sort((a, b) => a.y.compareTo(b.y));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: CustomPaint(painter: _OasisGroundPainter(pool, t)),
        ),
        for (final item in scenery) item.w,
      ],
    );
  }
}

/// Palm trees around the pool: foot of the trunk and size.
const List<({Offset base, double scale})> _palms = [
  (base: Offset(96, 126), scale: 1.25),
  (base: Offset(152, 110), scale: 1.55),
  (base: Offset(232, 108), scale: 1.4),
  (base: Offset(302, 124), scale: 1.2),
  (base: Offset(58, 168), scale: 1.5),
  (base: Offset(342, 162), scale: 1.55),
  (base: Offset(98, 222), scale: 1.3),
  (base: Offset(306, 226), scale: 1.15),
];

/// Camel herd in front of the oasis, walking down and to the right: the
/// camel images from the sign-in scene and where each one's feet start.
const List<({String asset, Size size, Offset feet})> _herd = [
  (
    asset: 'assets/images/auth_camel_0.png',
    size: Size(29.33, 37.33),
    feet: Offset(70, 262),
  ),
  (
    asset: 'assets/images/auth_camel_1.png',
    size: Size(31.67, 40.33),
    feet: Offset(116, 270),
  ),
  (
    asset: 'assets/images/auth_camel_3.png',
    size: Size(29.33, 37.33),
    feet: Offset(36, 290),
  ),
  (
    asset: 'assets/images/auth_camel_2.png',
    size: Size(29.33, 37.33),
    feet: Offset(160, 284),
  ),
  (
    asset: 'assets/images/auth_camel_5.png',
    size: Size(18.33, 23.33),
    feet: Offset(92, 300),
  ),
  (
    asset: 'assets/images/auth_camel_6.png',
    size: Size(29.33, 37.33),
    feet: Offset(130, 318),
  ),
  (
    asset: 'assets/images/auth_camel_4.png',
    size: Size(30.33, 38.67),
    feet: Offset(200, 306),
  ),
];

/// Each palm springs up a little after the one before it.
double _stagger(double t, int i, int count) =>
    ((t * (count + 2) - i) / 3).clamp(0.0, 1.0);

/// The herd is drawn a little larger than in the sign-in scene.
const double _camelScale = 1.3;

({double y, Widget w}) _camel(
  ({String asset, Size size, Offset feet}) c,
  int i,
  double shown,
  double seconds,
) {
  // Walking pace in scene units per second, down the slope.
  const step = Offset(0.887, 0.461);
  const pace = 13.0;
  final walked = step * (pace * seconds);
  // Rocking gait: each camel on its own beat.
  final bob = -1.1 * math.sin(seconds * 6 + i * 1.7).abs();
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

/// Dunes behind the oasis, the grass ring, and the pool with slow ripples.
class _OasisGroundPainter extends CustomPainter {
  final double shown;
  final double seconds;

  _OasisGroundPainter(this.shown, this.seconds);

  static const _duneFar = Color(0xFFE6D3A2);
  static const _duneNear = Color(0xFFDFC892);
  static const _grassOuter = Color(0xFFB9D08C);
  static const _grass = Color(0xFFA2C47F);
  static const _bank = Color(0xFFE2CE9A);
  static const _waterDeep = Color(0xFF62AEBC);
  static const _water = Color(0xFF86CBD0);
  static const _foam = Color(0xFFF8F4E8);

  static const Offset centre = Offset(198, 176);

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..style = PaintingStyle.fill;

    // Dunes on the horizon.
    final far = Path()
      ..moveTo(-10, 96)
      ..quadraticBezierTo(70, 40, 150, 78)
      ..quadraticBezierTo(240, 30, 320, 66)
      ..quadraticBezierTo(370, 44, 400, 58)
      ..lineTo(400, 112)
      ..quadraticBezierTo(200, 124, -10, 112)
      ..close();
    canvas.drawPath(far, fill..color = _duneFar);
    final near = Path()
      ..moveTo(-10, 112)
      ..quadraticBezierTo(60, 76, 130, 100)
      ..quadraticBezierTo(170, 112, 220, 104)
      ..quadraticBezierTo(300, 80, 400, 104)
      ..lineTo(400, 124)
      ..quadraticBezierTo(200, 134, -10, 124)
      ..close();
    canvas.drawPath(near, fill..color = _duneNear);

    if (shown <= 0) return;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(0.6 + 0.4 * shown);
    Rect oval(double rx, double ry, [double dy = 0]) =>
        Rect.fromCenter(center: Offset(0, dy), width: rx * 2, height: ry * 2);
    final a = (shown * 255).round();
    canvas.drawOval(oval(162, 70, 2), fill..color = _grassOuter.withAlpha(a));
    canvas.drawOval(oval(146, 62), fill..color = _grass.withAlpha(a));
    canvas.drawOval(oval(118, 47), fill..color = _bank.withAlpha(a));
    canvas.drawOval(oval(110, 42), fill..color = _waterDeep.withAlpha(a));
    canvas.drawOval(oval(104, 37, 3), fill..color = _water.withAlpha(a));

    // Ripples drifting outwards from the middle of the pool.
    final ripple = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 3; k++) {
      final f = ((seconds / 2.4) + k / 3) % 1.0;
      ripple.color = _foam.withAlpha((a * 0.7 * (1 - f)).round());
      canvas.drawArc(oval(22 + 70 * f, 8 + 26 * f, 4), math.pi * 1.1,
          math.pi * 0.8, false, ripple);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OasisGroundPainter old) =>
      old.shown != shown || old.seconds != seconds;
}

/// A date palm, in the sign-in scene's style, with fronds that sway.
class _PalmPainter extends CustomPainter {
  final Offset base;
  final double scale;
  final double grow;
  final double seconds;
  final double phase;

  _PalmPainter({
    required this.base,
    required this.scale,
    required this.grow,
    required this.seconds,
    required this.phase,
  });

  static const _shadow = Color(0x388A6A2E);
  static const _trunk = Color(0xFF8A6A3E);
  static const _leafDark = Color(0xFF3B7D52);
  static const _leafLight = Color(0xFF4E9360);
  static const _crown = Color(0xFF7A5A30);

  @override
  void paint(Canvas canvas, Size size) {
    if (grow <= 0) return;
    canvas.save();
    canvas.translate(base.dx, base.dy);
    final s = scale * (0.4 + 0.6 * grow);
    canvas.scale(s);
    final alpha = (grow.clamp(0.0, 1.0) * 255).round();

    // Wind: a slow lean of the whole crown plus quicker flutter per frond.
    final gust = math.sin(seconds * 2.1 + phase);
    final lean = 2.2 * gust;

    canvas.drawOval(
      Rect.fromCenter(center: const Offset(5, 1), width: 26, height: 9),
      Paint()..color = _shadow.withAlpha((0x38 * grow).round()),
    );

    final crown = Offset(5 + lean, -36);
    final trunk = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-2, -20, crown.dx, crown.dy);
    canvas.drawPath(
      trunk,
      Paint()
        ..color = _trunk.withAlpha(alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round,
    );

    const count = 7;
    for (var k = 0; k < count; k++) {
      final baseAngle = (9.5 + k * 28.3) * math.pi / 180;
      final flutter =
          0.16 * math.sin(seconds * 4.3 + phase + k * 0.9) + 0.08 * gust;
      final angle = baseAngle + flutter;
      final centre = crown + Offset(math.cos(angle) * 7, math.sin(angle) * 4);
      canvas.save();
      canvas.translate(centre.dx, centre.dy);
      canvas.rotate(angle);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 25, height: 7),
        Paint()..color = (k.isEven ? _leafDark : _leafLight).withAlpha(alpha),
      );
      canvas.restore();
    }
    canvas.drawCircle(crown, 2.5, Paint()..color = _crown.withAlpha(alpha));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PalmPainter old) =>
      old.grow != grow || old.seconds != seconds;
}

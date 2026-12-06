import '../../../../l10n/app_localizations.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes

// ───────────────────────── Colors ─────────────────────────

// ───────────────────────── Scaffold (hero + plane + sheet) ─────────────────────────
class AuthScaffold extends StatefulWidget {
  /// نسبة ارتفاع الصورة العلوية من الشاشة (0.46 للدخول، 0.30 للتسجيل)
  final double heroFraction;
  final Widget child;
  final IconData signIcon;
  final bool showBack;

  const AuthScaffold({
    super.key,
    required this.child,
    this.heroFraction = 0.40,
    this.signIcon = Icons.directions_bus_rounded,
    this.showBack = true,
  });

  @override
  State<AuthScaffold> createState() => _AuthScaffoldState();
}

class _AuthScaffoldState extends State<AuthScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _planeCtrl;

  @override
  void initState() {
    super.initState();
    _planeCtrl =
        AnimationController(vsync: this, duration: const Duration(seconds: 9))
          ..repeat();
  }

  @override
  void dispose() {
    _planeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final usableHeight = (mq.size.height - mq.viewInsets.bottom)
        .clamp(0.0, double.infinity)
        .toDouble();
    final heroHeight = usableHeight * widget.heroFraction;
    final topPad = mq.padding.top;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: AppColors.white,
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Hero ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: heroHeight + 40,
              child: Stack(
                children: [
                  const Positioned.fill(child: _SkyBackground()),
                  if (heroHeight >= topPad + 92)
                    Positioned(
                      bottom: 40,
                      right: 28,
                      child: _SignPost(icon: widget.signIcon),
                    ),
                  Positioned.fill(
                    child: _AnimatedPlane(
                      controller: _planeCtrl,
                      top: topPad + 62,
                    ),
                  ),
                ],
              ),
            ),

            // ── Back button ──
            if (widget.showBack && Navigator.of(context).canPop())
              PositionedDirectional(
                top: topPad + 8,
                start: 16,
                child: Material(
                  color: AppColors.white.withValues(alpha: 0.85),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Icon(
                          Directionality.of(context) == TextDirection.rtl
                              ? Icons.arrow_forward_ios_rounded
                              : Icons.arrow_back_ios_new_rounded,
                          size: 18,
                          color: AppColors.authText),
                    ),
                  ),
                ),
              ),

            // ── Sheet ──
            Positioned(
              left: 0,
              right: 0,
              bottom: mq.viewInsets.bottom,
              top: heroHeight,
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.shadowSoft,
                      blurRadius: 24,
                      offset: Offset(0, -6),
                    ),
                  ],
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final bottomPadding =
                        (mq.viewInsets.bottom == 0 ? mq.padding.bottom : 0.0) +
                            16.0;
                    const contentTopPadding = 44.0;
                    final contentHeight = (constraints.maxHeight -
                            contentTopPadding -
                            bottomPadding)
                        .clamp(0.0, double.infinity)
                        .toDouble();
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              24,
                              contentTopPadding,
                              24,
                              bottomPadding,
                            ),
                            child: ConstrainedBox(
                              constraints:
                                  BoxConstraints(minHeight: contentHeight),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.start,
                                children: [widget.child],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 12,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              key: const Key('auth-sheet-handle'),
                              width: 36,
                              height: 4,
                              decoration: BoxDecoration(
                                color: AppColors.authSheetHandle,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Plane ─────────────────────────
class _AnimatedPlane extends StatelessWidget {
  final Animation<double> controller;
  final double top;
  const _AnimatedPlane({required this.controller, required this.top});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      return AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          final t = controller.value;
          const planeSize = 26.0;
          const trailLen = 90.0;

          final x = -trailLen + (c.maxWidth + trailLen * 2) * t;
          final y = top + math.sin(t * math.pi * 4) * 10;
          final tilt = math.cos(t * math.pi * 4) * 0.12;

          double opacity = 1;
          if (t < 0.08) opacity = t / 0.08;
          if (t > 0.92) opacity = (1 - t) / 0.08;

          return Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Stack(
              children: [
                Positioned(
                  left: x - trailLen,
                  top: y + planeSize / 2 - 1,
                  child: Container(
                    width: trailLen,
                    height: 2,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: LinearGradient(colors: [
                        AppColors.white.withValues(alpha: 0),
                        AppColors.white.withValues(alpha: 0.85),
                      ]),
                    ),
                  ),
                ),
                Positioned(
                  left: x,
                  top: y,
                  child: Transform.rotate(
                    angle: math.pi / 2 + tilt,
                    child: const Icon(Icons.flight,
                        size: planeSize, color: AppColors.authPlane),
                  ),
                ),
              ],
            ),
          );
        },
      );
    });
  }
}

// ───────────────────────── Hero pieces ─────────────────────────
class _SkyBackground extends StatelessWidget {
  const _SkyBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.authSkyTop, AppColors.authSkyBottom],
        ),
      ),
      child: CustomPaint(painter: _MountainPainter(), size: Size.infinite),
    );
  }
}

class _MountainPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    _drawCrescentAndStar(canvas, Offset(w * 0.13, h * 0.24), h * 0.085);

    final cloud = Paint()..color = AppColors.white.withValues(alpha: 0.92);
    void drawCloud(double cx, double cy, double s) {
      canvas.drawCircle(Offset(cx, cy), 14 * s, cloud);
      canvas.drawCircle(Offset(cx + 16 * s, cy + 4 * s), 12 * s, cloud);
      canvas.drawCircle(Offset(cx - 16 * s, cy + 5 * s), 11 * s, cloud);
    }

    drawCloud(w * 0.40, h * 0.15, 1.0);
    drawCloud(w * 0.88, h * 0.10, 0.9);

    // Pale sun behind the arch.
    canvas.drawCircle(Offset(w * 0.50, h * 0.58), w * 0.12,
        Paint()..color = AppColors.authSun.withValues(alpha: 0.75));

    // Far dune.
    canvas.drawPath(
      _dune(w, h, h * 0.66, [w * 0.25, h * 0.58, w * 0.5, h * 0.64],
          [w * 0.78, h * 0.70, w, h * 0.60]),
      Paint()..color = AppColors.authDuneFar,
    );

    // Leptis-style broken columns either side of the arch.
    for (final c in [
      [0.215, 0.24],
      [0.255, 0.15],
      [0.525, 0.20],
      [0.565, 0.13],
    ]) {
      _drawColumn(canvas, Offset(w * c[0], h * 0.80), w * 0.022, h * c[1]);
    }

    _drawMarcusAureliusArch(
        canvas, Offset(w * 0.385, h * 0.80), w * 0.19, h * 0.40);

    _drawGhadamesHouses(canvas, w, h);

    _drawPalm(canvas, Offset(w * 0.09, h * 0.78), h * 0.34, flip: false);
    _drawPalm(canvas, Offset(w * 0.925, h * 0.79), h * 0.22, flip: true);

    // Middle and near dunes.
    canvas.drawPath(
      _dune(w, h, h * 0.75, [w * 0.30, h * 0.69, w * 0.55, h * 0.75],
          [w * 0.80, h * 0.80, w, h * 0.72]),
      Paint()..color = AppColors.authMountainLight,
    );
    canvas.drawPath(
      _dune(w, h, h * 0.81, [w * 0.30, h * 0.79, w * 0.60, h * 0.80],
          [w * 0.85, h * 0.84, w, h * 0.78]),
      Paint()..color = AppColors.authMountainDark,
    );
  }

  /// A dune ridge from the left edge at [startY] through two quadratic curves
  /// (each [control x, control y, end x, end y]), filled down to the bottom.
  Path _dune(
          double w, double h, double startY, List<double> a, List<double> b) =>
      Path()
        ..moveTo(0, startY)
        ..quadraticBezierTo(a[0], a[1], a[2], a[3])
        ..quadraticBezierTo(b[0], b[1], b[2], b[3])
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();

  /// The crescent and star of the Libyan flag, in white.
  void _drawCrescentAndStar(Canvas canvas, Offset c, double r) {
    final white = Paint()..color = AppColors.white;
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(Rect.fromCircle(center: c, radius: r)),
      Path()
        ..addOval(Rect.fromCircle(
            center: c.translate(r * 0.42, -r * 0.12), radius: r * 0.86)),
    );
    canvas.drawPath(moon, white);
    final star = Path();
    final sc = c.translate(r * 1.45, r * 0.15);
    final outer = r * 0.48;
    final inner = outer * 0.42;
    for (var i = 0; i < 10; i++) {
      final rad = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = sc + Offset(math.cos(a) * rad, math.sin(a) * rad);
      i == 0 ? star.moveTo(p.dx, p.dy) : star.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(star..close(), white);
  }

  void _drawColumn(Canvas canvas, Offset base, double width, double height) {
    final stone = Paint()..color = AppColors.landmarkStone;
    canvas.drawRect(
        Rect.fromLTRB(base.dx - width / 2, base.dy - height,
            base.dx + width / 2, base.dy),
        stone);
    canvas.drawRect(
        Rect.fromLTRB(base.dx - width * 0.8, base.dy - height,
            base.dx + width * 0.8, base.dy - height + width * 0.5),
        Paint()..color = AppColors.landmarkStoneShade);
  }

  /// Whitewashed Ghadames houses with crenellated rooftops and clay doors.
  void _drawGhadamesHouses(Canvas canvas, double w, double h) {
    final wall = Paint()..color = AppColors.authHouseWall;
    final side = Paint()..color = AppColors.authHouseShade;
    final door = Paint()..color = AppColors.authHouseDoor;
    // [left, top, right] as fractions; all stand on the same ground line.
    final ground = h * 0.80;
    const houses = [
      [0.655, 0.63, 0.715],
      [0.690, 0.55, 0.735],
      [0.725, 0.60, 0.780],
      [0.790, 0.67, 0.835],
    ];
    for (final hs in houses) {
      final l = w * hs[0], t = h * hs[1], r = w * hs[2];
      canvas.drawRect(Rect.fromLTRB(r - (r - l) * 0.14, t, r, ground), side);
      canvas.drawRect(Rect.fromLTRB(l, t, r - (r - l) * 0.14, ground), wall);
      // Crenellations.
      final teeth = 3;
      final tw = (r - l) / (teeth * 2);
      for (var i = 0; i < teeth; i++) {
        final x = l + tw * (i * 2 + 0.5);
        canvas.drawPath(
            Path()
              ..moveTo(x, t)
              ..lineTo(x + tw / 2, t - tw * 0.9)
              ..lineTo(x + tw, t)
              ..close(),
            wall);
      }
      // Arched door.
      final dw = (r - l) * 0.34;
      final dx = l + (r - l) * 0.43;
      final dTop = ground - (ground - t) * 0.42;
      canvas.drawPath(
        Path()
          ..moveTo(dx - dw / 2, ground)
          ..lineTo(dx - dw / 2, dTop + dw / 2)
          ..arcToPoint(Offset(dx + dw / 2, dTop + dw / 2),
              radius: Radius.circular(dw / 2))
          ..lineTo(dx + dw / 2, ground)
          ..close(),
        door,
      );
      // Small window.
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(dx, t + (ground - t) * 0.22),
              width: dw * 0.45,
              height: dw * 0.6),
          door);
    }
  }

  /// A date palm: a gently curved trunk and drooping fronds.
  void _drawPalm(Canvas canvas, Offset base, double height,
      {required bool flip}) {
    final dir = flip ? -1.0 : 1.0;
    final top = base.translate(dir * height * 0.08, -height);
    canvas.drawPath(
      Path()
        ..moveTo(base.dx, base.dy)
        ..quadraticBezierTo(base.dx - dir * height * 0.06,
            base.dy - height * 0.5, top.dx, top.dy),
      Paint()
        ..color = AppColors.authPalmTrunk
        ..style = PaintingStyle.stroke
        ..strokeWidth = height * 0.045
        ..strokeCap = StrokeCap.round,
    );
    final leaf = Paint()..color = AppColors.authPalmLeaf;
    final len = height * 0.42;
    for (final a in [-2.6, -2.1, -1.55, -1.0, -0.5]) {
      final angle = a;
      final tip = top +
          Offset(math.cos(angle) * len, math.sin(angle) * len + len * 0.35);
      final ctrl = top +
          Offset(math.cos(angle) * len * 0.55, math.sin(angle) * len * 0.75);
      final normal = Offset(-math.sin(angle), math.cos(angle)) * (len * 0.12);
      canvas.drawPath(
        Path()
          ..moveTo(top.dx, top.dy)
          ..quadraticBezierTo(
              ctrl.dx + normal.dx, ctrl.dy + normal.dy, tip.dx, tip.dy)
          ..quadraticBezierTo(
              ctrl.dx - normal.dx, ctrl.dy - normal.dy, top.dx, top.dy)
          ..close(),
        leaf,
      );
    }
  }

  /// The Arch of Marcus Aurelius in Tripoli: a marble Roman arch with an
  /// arched passage, side pilasters and a heavy attic, seen from the front.
  /// [base] is the centre of its foot, [width] and [height] its body size.
  void _drawMarcusAureliusArch(
      Canvas canvas, Offset base, double width, double height) {
    final stone = Paint()..color = AppColors.landmarkStone;
    final shade = Paint()..color = AppColors.landmarkStoneShade;
    final opening = Paint()..color = AppColors.landmarkOpening;
    final left = base.dx - width / 2;
    final top = base.dy - height;

    // Attic block and cornice on top.
    canvas.drawRect(
        Rect.fromLTRB(
            left - width * 0.04, top - height * 0.22, left + width * 1.04, top),
        shade);
    canvas.drawRect(
        Rect.fromLTRB(left - width * 0.10, top - height * 0.28,
            left + width * 1.10, top - height * 0.22),
        stone);

    // Body.
    canvas.drawRect(Rect.fromLTRB(left, top, left + width, base.dy), stone);

    // Pilasters with capitals.
    for (final x in [left + width * 0.08, left + width * 0.92]) {
      canvas.drawRect(
          Rect.fromLTRB(
              x - width * 0.05, top + height * 0.04, x + width * 0.05, base.dy),
          Paint()..color = AppColors.white.withValues(alpha: 0.55));
      canvas.drawRect(
          Rect.fromLTRB(
              x - width * 0.08, top, x + width * 0.08, top + height * 0.05),
          shade);
    }

    // Central arched passage.
    final archW = width * 0.44;
    final archTop = top + height * 0.24;
    canvas.drawPath(
      Path()
        ..moveTo(base.dx - archW / 2, base.dy)
        ..lineTo(base.dx - archW / 2, archTop + archW / 2)
        ..arcToPoint(Offset(base.dx + archW / 2, archTop + archW / 2),
            radius: Radius.circular(archW / 2))
        ..lineTo(base.dx + archW / 2, base.dy)
        ..close(),
      opening,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _SignPost extends StatelessWidget {
  final IconData icon;
  const _SignPost({required this.icon});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: AppColors.authSignpost,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.authSignpostBorder, width: 3),
          ),
          child: Icon(icon, color: AppColors.white, size: 28),
        ),
        Container(
          key: const ValueKey('bus-stop-sign-pole'),
          width: 4,
          height: 34,
          color: AppColors.authSignpostPole,
        ),
      ],
    );
  }
}

// ───────────────────────── Text ─────────────────────────
class AuthTitle extends StatelessWidget {
  final String line1;
  final String line2;
  final String? subtitle;
  const AuthTitle(
      {super.key, required this.line1, required this.line2, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          line1,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.authText,
            height: 1.2,
          ),
        ),
        Text(
          line2,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.authNavy,
            height: 1.3,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              color: AppColors.authHint,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  }
}

// ───────────────────────── Input ─────────────────────────
class AuthInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  const AuthInput({
    super.key,
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.errorText,
    this.onChanged,
  });

  OutlineInputBorder _border(Color c, [double w = 0]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
      );

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onChanged: onChanged,
      style: GoogleFonts.poppins(fontSize: 14, color: AppColors.authText),
      cursorColor: AppColors.authNavy,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.poppins(fontSize: 13, color: AppColors.authHint),
        errorText: errorText,
        errorStyle:
            GoogleFonts.poppins(fontSize: 11, color: AppColors.authError),
        prefixIcon: Icon(icon, size: 20, color: AppColors.authHint),
        suffixIcon: suffix,
        filled: true,
        fillColor: AppColors.authFieldBackground,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        border: _border(AppColors.transparent),
        enabledBorder: _border(AppColors.transparent),
        focusedBorder: _border(AppColors.authNavy, 1.4),
        errorBorder: _border(AppColors.authError, 1.2),
        focusedErrorBorder: _border(AppColors.authError, 1.4),
      ),
    );
  }
}

// ───────────────────────── Buttons ─────────────────────────
class GoogleG extends StatelessWidget {
  const GoogleG({super.key});

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (r) => const SweepGradient(colors: [
        AppColors.googleRed,
        AppColors.googleYellow,
        AppColors.googleGreen,
        AppColors.googleBlue,
        AppColors.googleRed,
      ]).createShader(r),
      child: Text('G',
          style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.white)),
    );
  }
}

class OrDivider extends StatelessWidget {
  final String? text;
  const OrDivider({super.key, this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: AppColors.authLine)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(text ?? AppLocalizations.of(context).orSignUpWith,
              style:
                  GoogleFonts.poppins(fontSize: 11, color: AppColors.authHint)),
        ),
        const Expanded(child: Divider(color: AppColors.authLine)),
      ],
    );
  }
}

/// سطر "نص عادي + رابط ملوّن" مثل: Don't have an account? Create an account
class AuthFooterLink extends StatelessWidget {
  final String text;
  final String link;
  final VoidCallback onTap;
  const AuthFooterLink(
      {super.key, required this.text, required this.link, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text.rich(
          TextSpan(
            text: '$text ',
            style: GoogleFonts.poppins(fontSize: 12, color: AppColors.authText),
            children: [
              TextSpan(
                text: link,
                style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.authNavy),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

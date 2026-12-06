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

    final cloud = Paint()..color = AppColors.white.withValues(alpha: 0.92);
    void drawCloud(double cx, double cy, double s) {
      canvas.drawCircle(Offset(cx, cy), 14 * s, cloud);
      canvas.drawCircle(Offset(cx + 16 * s, cy + 4 * s), 12 * s, cloud);
      canvas.drawCircle(Offset(cx - 16 * s, cy + 5 * s), 11 * s, cloud);
    }

    drawCloud(w * 0.14, h * 0.20, 1.0);
    drawCloud(w * 0.86, h * 0.12, 0.9);

    // Pale sun behind the arch.
    canvas.drawCircle(Offset(w * 0.62, h * 0.42), w * 0.13,
        Paint()..color = AppColors.authSun.withValues(alpha: 0.75));

    // Far dune.
    canvas.drawPath(
      _dune(w, h, h * 0.62, [w * 0.25, h * 0.54, w * 0.5, h * 0.62],
          [w * 0.78, h * 0.68, w, h * 0.58]),
      Paint()..color = AppColors.authDuneFar,
    );

    _drawPalm(canvas, Offset(w * 0.11, h * 0.82), h * 0.38, flip: false);
    _drawPalm(canvas, Offset(w * 0.76, h * 0.76), h * 0.26, flip: true);

    final archBase = Offset(w * 0.5, h * 0.73);
    final archWidth = w * 0.26;
    _drawMarcusAureliusArch(canvas, archBase, archWidth, h * 0.36);

    // Middle and near dunes.
    canvas.drawPath(
      _dune(w, h, h * 0.74, [w * 0.25, h * 0.68, w * 0.5, h * 0.74],
          [w * 0.78, h * 0.80, w, h * 0.70]),
      Paint()..color = AppColors.authMountainLight,
    );
    canvas.drawPath(
      _dune(w, h, h * 0.82, [w * 0.30, h * 0.78, w * 0.60, h * 0.82],
          [w * 0.85, h * 0.86, w, h * 0.80]),
      Paint()..color = AppColors.authMountainDark,
    );

    _drawRoad(canvas, w, h, archBase, archWidth * 0.44);
  }

  /// A road that starts wide at the bottom of the scene and narrows in
  /// perspective into the arch's passage, with a dashed centre line.
  void _drawRoad(
      Canvas canvas, double w, double h, Offset end, double endWidth) {
    final bottomHalf = w * 0.30;
    canvas.drawPath(
      Path()
        ..moveTo(end.dx - endWidth / 2, end.dy)
        ..lineTo(end.dx + endWidth / 2, end.dy)
        ..lineTo(end.dx + bottomHalf, h)
        ..lineTo(end.dx - bottomHalf, h)
        ..close(),
      Paint()..color = AppColors.authRoad,
    );
    // Sandy kerbs.
    final kerb = Paint()
      ..color = AppColors.authRoadKerb
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawLine(Offset(end.dx - endWidth / 2, end.dy),
        Offset(end.dx - bottomHalf, h), kerb);
    canvas.drawLine(Offset(end.dx + endWidth / 2, end.dy),
        Offset(end.dx + bottomHalf, h), kerb);
    // Dashes grow as they come closer.
    final dash = Paint()..color = AppColors.authRoadLine;
    final span = h - end.dy;
    for (final t in [0.06, 0.22, 0.44, 0.72]) {
      final y0 = end.dy + span * t;
      final len = span * (0.05 + t * 0.12);
      final wid = 1.0 + t * 3.0;
      canvas.drawRect(
          Rect.fromLTRB(end.dx - wid / 2, y0, end.dx + wid / 2, y0 + len),
          dash);
    }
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
  /// arched passage, pilasters, side niches and its octagonal dome, seen from
  /// the front. [base] is the centre of its foot, [width] and [height] its
  /// body size.
  void _drawMarcusAureliusArch(
      Canvas canvas, Offset base, double width, double height) {
    final stone = Paint()..color = AppColors.landmarkStone;
    final shade = Paint()..color = AppColors.landmarkStoneShade;
    final opening = Paint()..color = AppColors.landmarkOpening;
    final left = base.dx - width / 2;
    final top = base.dy - height;

    // Octagonal dome on a low drum.
    final domeW = width * 0.58;
    final drumTop = top - height * 0.09;
    canvas.drawRect(
        Rect.fromLTRB(base.dx - domeW / 2, drumTop, base.dx + domeW / 2, top),
        shade);
    final domeH = height * 0.22;
    canvas.drawPath(
      Path()
        ..moveTo(base.dx - domeW / 2, drumTop)
        ..lineTo(base.dx - domeW * 0.36, drumTop - domeH * 0.62)
        ..lineTo(base.dx - domeW * 0.14, drumTop - domeH)
        ..lineTo(base.dx + domeW * 0.14, drumTop - domeH)
        ..lineTo(base.dx + domeW * 0.36, drumTop - domeH * 0.62)
        ..lineTo(base.dx + domeW / 2, drumTop)
        ..close(),
      stone,
    );
    final facet = Paint()
      ..color = AppColors.landmarkStoneShade
      ..strokeWidth = 1.2;
    canvas.drawLine(Offset(base.dx - domeW * 0.14, drumTop - domeH),
        Offset(base.dx - domeW * 0.20, drumTop), facet);
    canvas.drawLine(Offset(base.dx + domeW * 0.14, drumTop - domeH),
        Offset(base.dx + domeW * 0.20, drumTop), facet);

    // Body and cornice.
    canvas.drawRect(Rect.fromLTRB(left, top, left + width, base.dy), stone);
    canvas.drawRect(
        Rect.fromLTRB(
            left - width * 0.05, top, left + width * 1.05, top + height * 0.07),
        shade);
    canvas.drawRect(
        Rect.fromLTRB(left - width * 0.02, top + height * 0.07,
            left + width * 1.02, top + height * 0.10),
        stone);

    // Pilasters.
    for (final dx in [-width * 0.25, width * 0.25]) {
      canvas.drawRect(
          Rect.fromLTRB(
              base.dx + dx - 2, top + height * 0.12, base.dx + dx + 2, base.dy),
          shade);
    }

    // Side niches.
    final nicheW = width * 0.11;
    for (final dx in [-width * 0.37, width * 0.37]) {
      final cx = base.dx + dx;
      final nTop = top + height * 0.36;
      final nBottom = base.dy - height * 0.22;
      canvas.drawPath(
        Path()
          ..moveTo(cx - nicheW / 2, nBottom)
          ..lineTo(cx - nicheW / 2, nTop + nicheW / 2)
          ..arcToPoint(Offset(cx + nicheW / 2, nTop + nicheW / 2),
              radius: Radius.circular(nicheW / 2))
          ..lineTo(cx + nicheW / 2, nBottom)
          ..close(),
        shade,
      );
    }

    // Central arched passage with its voussoir ring.
    final archW = width * 0.44;
    final archTop = top + height * 0.28;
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
    canvas.drawPath(
      Path()
        ..addArc(
            Rect.fromCircle(
                center: Offset(base.dx, archTop + archW / 2),
                radius: archW / 2 + 3),
            math.pi,
            math.pi),
      Paint()
        ..color = AppColors.landmarkStoneShade
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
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

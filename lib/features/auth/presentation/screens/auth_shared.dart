import '../../../../l10n/app_localizations.dart';

import 'package:flutter/material.dart';
import '../../../../core/constants/app_theme.dart';
import '../../../../core/constants/app_colors.dart';
import '../widgets/auth_hero_scene.dart';
import '../../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes

// ───────────────────────── Colors ─────────────────────────

// ───────────────────────── Scaffold (hero scene + sheet) ─────────────────────────
class AuthScaffold extends StatelessWidget {
  /// نسبة ارتفاع الصورة العلوية من الشاشة (0.36 للدخول، 0.30 للتسجيل)
  final double heroFraction;
  final Widget child;

  /// لم يعد مستخدماً: المشهد الجديد يحتوي الحافلة. يبقى للتوافق مع الشاشات.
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
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final usableHeight = (mq.size.height - mq.viewInsets.bottom)
        .clamp(0.0, double.infinity)
        .toDouble();
    final heroHeight = usableHeight * heroFraction;
    final topPad = mq.padding.top;

    // These screens are always light, so the shared buttons must be too.
    return Theme(
      data: AppTheme.lightTheme(
        isArabic: Localizations.localeOf(context).languageCode == 'ar',
      ),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: AppColors.white,
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── Hero: isometric scene (Tripoli, Libya), bus and camels moving ──
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: heroHeight + 40,
                child: const ColoredBox(
                  color: AppColors.sand,
                  child: AuthHeroScene(),
                ),
              ),

              // ── Back button ──
              if (showBack && Navigator.of(context).canPop())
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
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final bottomPadding = (mq.viewInsets.bottom == 0
                              ? mq.padding.bottom
                              : 0.0) +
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
                                  children: [child],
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
      ),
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
        errorMaxLines: 2,
        errorStyle:
            GoogleFonts.poppins(fontSize: 12, color: AppColors.authError),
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
                  GoogleFonts.poppins(fontSize: 12, color: AppColors.authHint)),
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
        padding: const EdgeInsets.symmetric(vertical: 14),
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

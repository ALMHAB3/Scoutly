import 'package:flutter/material.dart';

/// ألوان التطبيق — مصدر الحقيقة الوحيد لكل ألوان Scoutly.
/// استخدم هذه الثوابت مباشرةً في الـ Widgets بدل أي ألوان hardcoded.
abstract class AppColors {
  // ── Libya identity (sand, sea teal, terracotta, amber) ───
  static const Color primaryPressed = Color(0xFF0B4B56);
  static const Color onAccent = Color(0xFF2A1F0F);
  static const Color sand = Color(0xFFEEE0BC);
  static const Color sea = Color(0xFF86CBD0);

  // ── Primary ──────────────────────────────────────────────
  static const Color primary = Color(0xFF0E5A67);
  static const Color primaryLight = Color(0xFF4FA3B3);
  static const Color primarySurface = Color(0xFFE3F0F2);

  // ── Accent ───────────────────────────────────────────────
  static const Color accentTeal = Color(0xFF00B8D9);
  static const Color accentGreen = Color(0xFF2F6B4A);
  static const Color accentOrange = Color(0xFFB24C2A);
  static const Color accentRed = Color(0xFFC93A3F);
  static const Color accentYellow = Color(0xFFE8A12F);
  static const Color accentPurple = Color(0xFF7C3AED);

  // ── Neutral ──────────────────────────────────────────────
  static const Color background = Color(0xFFFBF6EA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSecondary = Color(0xFFF5F0E4);
  static const Color border = Color(0xFFEAE4D4);
  static const Color divider = Color(0xFFEFE9DA);

  // ── Text (Light) ─────────────────────────────────────────
  static const Color textPrimary = Color(0xFF1E2430);
  static const Color textSecondary = Color(0xFF5B6070);
  static const Color textHint = Color(0xFF646A7A);

  // ── Dark Mode ────────────────────────────────────────────
  static const Color darkBackground = Color(0xFF0B1120);
  static const Color darkSurface = Color(0xFF131D30);
  static const Color darkSurfaceSecondary = Color(0xFF1A2640);
  static const Color darkBorder = Color(0xFF253450);
  static const Color darkTextPrimary = Color(0xFFEFF2F9);
  static const Color darkTextSecondary = Color(0xFF9AABC4);
  static const Color darkTint = Color(0xFF17323C);

  // Lighter versions of the brand and status colours: the normal ones are
  // too dark to read on the dark surfaces.
  static const Color darkPrimary = Color(0xFF7CC4D1);
  static const Color darkDanger = Color(0xFFFF8A8A);
  static const Color darkSuccess = Color(0xFF7CC79B);
  static const Color darkWarning = Color(0xFFF0A27F);

  // ── Basic colours (same values as Flutter's Colors.*) ────
  static const Color white = Color(0xFFFFFFFF);
  static const Color white70 = Color(0xB3FFFFFF);
  static const Color white54 = Color(0x8AFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color black54 = Color(0x8A000000);
  static const Color transparent = Color(0x00000000);
  static const Color amber = Color(0xFFFFC107);
  static const Color red = Color(0xFFF44336);
  static const Color grey = Color(0xFF9E9E9E);

  // ── Overlays (black with transparency) ───────────────────
  static const Color overlayClear = Color(0x00000000);
  static const Color shadowSoft = Color(0x1A000000);
  static const Color overlayLight = Color(0x33000000);
  static const Color overlayMedium = Color(0x55000000);
  static const Color overlayStrong = Color(0x99000000);
  static const Color overlayHeavy = Color(0xE6000000);

  // ── Auth screens (login, register, password reset) ───────
  static const Color authNavy = Color(0xFF0E5A67);
  static const Color authFieldBackground = Color(0xFFF4F5F8);
  static const Color authHint = Color(0xFF646A7A);
  static const Color authText = Color(0xFF1E2430);
  static const Color authLine = Color(0xFFEAE4D4);
  static const Color authError = Color(0xFFC93A3F);
  static const Color authSheetHandle = Color(0xFFE3E6EE);
  static const Color authCheckboxBorder = Color(0xFFB8BFCE);

  // ── Password strength meter ──────────────────────────────
  static const Color strengthWeak = Color(0xFFE5484D);
  static const Color strengthFair = Color(0xFFF5A623);
  static const Color strengthGood = Color(0xFF3DB26E);
  static const Color strengthStrong = Color(0xFF1F9D55);
  static const Color strengthEmpty = Color(0xFFE3E6EE);

  // ── Google logo ──────────────────────────────────────────
  static const Color googleRed = Color(0xFFEA4335);
  static const Color googleYellow = Color(0xFFFBBC05);
  static const Color googleGreen = Color(0xFF34A853);
  static const Color googleBlue = Color(0xFF4285F4);

  // ── Home screen ──────────────────────────────────────────
  static const Color homePrimary = Color(0xFF0E5A67);
  static const Color homeText = Color(0xFF1E2430);
  static const Color homeMuted = Color(0xFF646A7A);
  static const Color homeField = Color(0xFFF4F5F8);
  static const Color homeToggleBackground = Color(0xFFF1EEE6);
  static const Color homeTint = Color(0xFFE3F0F2);
  static const Color homeDivider = Color(0xFFEAE4D4);
  static const Color homeGreeting = Color(0xFFC9E3E8);
  static const Color homeBadge = Color(0xFFE8A12F);
  static const Color homeSecondaryText = Color(0xFF5B6070);

  // ── Splash ───────────────────────────────────────────────
  static const Color splashBackground = Color(0xFFFBF6EA);

  // ── Flight seat map ──────────────────────────────────────
  static const Color seatNavy = Color(0xFF1E1B4B);
  static const Color seatInk = Color(0xFF172033);
  static const Color seatMuted = Color(0xFF646A7A);
  static const Color seatLine = Color(0xFFE7EAF1);
  static const Color seatMapInk = Color(0xFF20263A);
  static const Color seatMapMuted = Color(0xFF646A7A);
  static const Color seatAvailable = Color(0xFFE8ECF5);
  static const Color seatTaken = Color(0xFF5A6276);
  static const Color seatTakenText = Color(0xCCFFFFFF);
  static const Color seatPlaceholder = Color(0xFFE9ECF3);

  // ── Classic booking confirmation (attractions, packages) ─
  static const Color confirmationBackground = Color(0xFF0B1020);
  static const Color confirmationIcon = Color(0xFF8B9BFF);
  static const Color confirmationSubtitle = Color(0xFFB6C0E0);

  // ── My Trips empty-state illustration (map and pins) ─────
  static const Color illustrationPaper = Color(0xFFFDF3E3);
  static const Color illustrationSea = Color(0xFF1A56C4);
  static const Color illustrationSeaLight = Color(0xFF2E6BDB);
  static const Color illustrationLand = Color(0xFF9CC3F5);
  static const Color illustrationFold = Color(0xFFF3E2C7);
  static const Color illustrationFoldLine = Color(0xFFE8D5B5);
  static const Color illustrationStroke = Color(0xFF8A6D3B);
  static const Color illustrationPinYellow = Color(0xFFF5A623);
  static const Color illustrationPinOrange = Color(0xFFF06E1D);
  static const Color illustrationPinShadow = Color(0xFFB74A0A);
  static const Color illustrationSun = Color(0xFFF5C142);
  static const Color illustrationDot = Color(0xFF0B2B66);

  // ── Map layers ───────────────────────────────────────────
  static const Color mapCafe = Color(0xFF8D6E63);

  // ── Gradients ────────────────────────────────────────────
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0E5A67), Color(0xFF0A4450)],
  );

  static const LinearGradient skyGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0E5A67), Color(0xFF4FA3B3)],
  );

  static const LinearGradient sunsetGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFB24C2A), Color(0xFFE8A12F)],
  );

  static const LinearGradient greenGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF00C896), Color(0xFF00B8D9)],
  );

  static const LinearGradient purpleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7C3AED), Color(0xFF0E5A67)],
  );

  // قائمة تدرجات الوجهات — تُستخدم عشوائياً على بطاقات الحزم السياحية
  static const List<LinearGradient> destinationGradients = [
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0E5A67), Color(0xFF4FA3B3)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF7C3AED), Color(0xFFEC4899)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2F6B4A), Color(0xFF0E5A67)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFB24C2A), Color(0xFFE8A12F)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF0A3A44), Color(0xFF0E5A67)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF00B8D9), Color(0xFF00C896)]),
  ];
}

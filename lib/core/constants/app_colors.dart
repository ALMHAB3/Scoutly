import 'package:flutter/material.dart';

/// ألوان التطبيق — مصدر الحقيقة الوحيد لكل ألوان Scoutly.
/// هوية صحراوية ليبية: طين محروق، رمال، ذهب الكثبان، نخيل الواحات، وليل الصحراء.
/// استخدم هذه الثوابت مباشرةً في الـ Widgets بدل أي ألوان hardcoded.
abstract class AppColors {
  // ── Primary ──────────────────────────────────────────────
  static const Color primary = Color(0xFFB0532A);
  static const Color primaryLight = Color(0xFFD9824F);
  static const Color primarySurface = Color(0xFFF8EADD);

  // ── Accent ───────────────────────────────────────────────
  static const Color accentTeal = Color(0xFF2A9D8F);
  static const Color accentGreen = Color(0xFF3E9B62);
  static const Color accentOrange = Color(0xFFE07A2F);
  static const Color accentRed = Color(0xFFD64545);
  static const Color accentYellow = Color(0xFFE9B949);
  static const Color accentPurple = Color(0xFF7A4E7E);

  // ── Neutral ──────────────────────────────────────────────
  static const Color background = Color(0xFFFAF5EE);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSecondary = Color(0xFFF4ECE1);
  static const Color border = Color(0xFFEADFCF);
  static const Color divider = Color(0xFFF0E7DA);

  // ── Text (Light) ─────────────────────────────────────────
  static const Color textPrimary = Color(0xFF2B1D14);
  static const Color textSecondary = Color(0xFF8A7563);
  static const Color textHint = Color(0xFFC2B19E);

  // ── Dark Mode ────────────────────────────────────────────
  static const Color darkBackground = Color(0xFF17110C);
  static const Color darkSurface = Color(0xFF221A13);
  static const Color darkSurfaceSecondary = Color(0xFF2D2219);
  static const Color darkBorder = Color(0xFF3E3024);
  static const Color darkTextPrimary = Color(0xFFF6EEE3);
  static const Color darkTextSecondary = Color(0xFFB39E89);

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
  static const Color authNavy = Color(0xFF8A3B1C);
  static const Color authFieldBackground = Color(0xFFF7F0E6);
  static const Color authHint = Color(0xFFA8977F);
  static const Color authText = Color(0xFF2B1D14);
  static const Color authLine = Color(0xFFEFE4D4);
  static const Color authError = Color(0xFFE5484D);
  static const Color authSkyTop = Color(0xFF5FAEE9);
  static const Color authSkyBottom = Color(0xFFCDE8F8);
  static const Color authMountainLight = Color(0xFFE8B35E);
  static const Color authMountainDark = Color(0xFFD9963F);
  static const Color authDuneFar = Color(0xFFF2D293);
  static const Color authSun = Color(0xFFF1E3B5);
  static const Color authPlane = Color(0xFF1F3A93);
  static const Color authPalmLeaf = Color(0xFF2E8B57);
  static const Color authPalmTrunk = Color(0xFF7A4A22);
  static const Color authHouseWall = Color(0xFFFBF6EC);
  static const Color authHouseShade = Color(0xFFE6DCCB);
  static const Color authHouseDoor = Color(0xFFB5532B);
  static const Color authSignpost = Color(0xFFE9B949);
  static const Color authSignpostBorder = Color(0xFF7A4A12);
  static const Color authSignpostPole = Color(0xFFA8977F);
  static const Color authSheetHandle = Color(0xFFEADFCF);
  static const Color authCheckboxBorder = Color(0xFFC9B8A2);

  // ── Password strength meter ──────────────────────────────
  static const Color strengthWeak = Color(0xFFE5484D);
  static const Color strengthFair = Color(0xFFF5A623);
  static const Color strengthGood = Color(0xFF3DB26E);
  static const Color strengthStrong = Color(0xFF1F9D55);
  static const Color strengthEmpty = Color(0xFFEFE5D8);

  // ── Google logo ──────────────────────────────────────────
  static const Color googleRed = Color(0xFFEA4335);
  static const Color googleYellow = Color(0xFFFBBC05);
  static const Color googleGreen = Color(0xFF34A853);
  static const Color googleBlue = Color(0xFF4285F4);

  // ── Home screen ──────────────────────────────────────────
  static const Color homePrimary = Color(0xFFB0532A);
  static const Color homeText = Color(0xFF2B1D14);
  static const Color homeMuted = Color(0xFF9A8573);
  static const Color homeField = Color(0xFFFAF4EC);
  static const Color homeToggleBackground = Color(0xFFF4EBDF);
  static const Color homeTint = Color(0xFFF8EADD);
  static const Color homeDivider = Color(0xFFEDE2D3);
  static const Color homeGreeting = Color(0xFFF6D9BF);
  static const Color homeBadge = Color(0xFFE9B949);
  static const Color homeSecondaryText = Color(0xFF6E5A4A);

  // ── Landmark illustration (Arch of Marcus Aurelius, Tripoli) ──
  static const Color landmarkStone = Color(0xFFF6E7CF);
  static const Color landmarkStoneShade = Color(0xFFD9B88E);
  static const Color landmarkOpening = Color(0xFF9C5A2E);

  // ── Splash ───────────────────────────────────────────────
  static const Color splashBackground = Color(0xFFFDF8F2);

  // ── Flight seat map ──────────────────────────────────────
  static const Color seatNavy = Color(0xFF5A2A14);
  static const Color seatInk = Color(0xFF2B1D14);
  static const Color seatMuted = Color(0xFF8E7B6A);
  static const Color seatLine = Color(0xFFEDE3D6);
  static const Color seatMapInk = Color(0xFF33251B);
  static const Color seatMapMuted = Color(0xFF968372);
  static const Color seatAvailable = Color(0xFFF3E9DC);
  static const Color seatTaken = Color(0xFF6B5A4C);
  static const Color seatTakenText = Color(0xCCFFFFFF);
  static const Color seatPlaceholder = Color(0xFFEFE5D8);

  // ── Classic booking confirmation (attractions, packages) ─
  static const Color confirmationBackground = Color(0xFF1E140D);
  static const Color confirmationIcon = Color(0xFFE9B949);
  static const Color confirmationSubtitle = Color(0xFFE0C9AE);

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
  // Desert identity: terracotta, dune gold, oasis palms, Saharan dusk.
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFC0602F), Color(0xFF8A3B1C)],
  );

  static const LinearGradient skyGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF8A3B1C), Color(0xFFD9824F)],
  );

  static const LinearGradient sunsetGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFE07A2F), Color(0xFFE9B949)],
  );

  static const LinearGradient greenGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3E9B62), Color(0xFF2A9D8F)],
  );

  static const LinearGradient purpleGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7A4E7E), Color(0xFFB0532A)],
  );

  // قائمة تدرجات الوجهات — تُستخدم عشوائياً على بطاقات الحزم السياحية
  static const List<LinearGradient> destinationGradients = [
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF8A3B1C), Color(0xFFD9824F)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF7A4E7E), Color(0xFFD9824F)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF3E9B62), Color(0xFF8A3B1C)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE07A2F), Color(0xFFE9B949)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF4A2A18), Color(0xFFB0532A)]),
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF2A9D8F), Color(0xFF3E9B62)]),
  ];
}

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// The app's fonts ship in assets/fonts/google, so no download is needed.
/// They are loaded before the first screen: text measured with a fallback
/// font keeps the wrong size (cut-off chip labels) when the real one arrives.
abstract class AppFonts {
  static const List<FontWeight> weights = [
    FontWeight.w400,
    FontWeight.w500,
    FontWeight.w600,
    FontWeight.w700,
    FontWeight.w800,
  ];

  static Future<void> preload() async {
    try {
      await GoogleFonts.pendingFonts([
        for (final weight in weights) ...[
          GoogleFonts.cairo(fontWeight: weight),
          GoogleFonts.plusJakartaSans(fontWeight: weight),
          GoogleFonts.poppins(fontWeight: weight),
        ],
      ]).timeout(const Duration(seconds: 3));
    } catch (error) {
      debugPrint('Fonts were not preloaded: $error');
    }
  }
}

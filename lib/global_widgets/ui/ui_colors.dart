import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Light/dark aware colours used by the shared UI widgets.
/// Usage: `context.uiInk`, `context.uiSurface`...
extension UiColors on BuildContext {
  bool get uiIsDark => Theme.of(this).brightness == Brightness.dark;

  /// Page background behind cards.
  Color get uiPageBackground =>
      uiIsDark ? AppColors.darkBackground : AppColors.background;

  /// Card / sheet background.
  Color get uiSurface => uiIsDark ? AppColors.darkSurface : AppColors.surface;

  /// Card borders and dividers.
  Color get uiBorder => uiIsDark ? AppColors.darkBorder : AppColors.border;

  /// Main text.
  Color get uiInk =>
      uiIsDark ? AppColors.darkTextPrimary : AppColors.textPrimary;

  /// Secondary text and icons.
  Color get uiMuted =>
      uiIsDark ? AppColors.darkTextSecondary : AppColors.textSecondary;

  /// Input fields and quiet boxes inside a card.
  Color get uiField =>
      uiIsDark ? AppColors.darkSurfaceSecondary : AppColors.surfaceSecondary;

  /// Light brand tint behind icons and notes.
  Color get uiTint => uiIsDark ? AppColors.darkTint : AppColors.primarySurface;

  /// Brand colour for text and icons. For filled backgrounds under white text
  /// keep [AppColors.primary].
  Color get uiPrimary => uiIsDark ? AppColors.darkPrimary : AppColors.primary;

  /// Status colours for text and icons.
  Color get uiDanger => uiIsDark ? AppColors.darkDanger : AppColors.accentRed;
  Color get uiSuccess =>
      uiIsDark ? AppColors.darkSuccess : AppColors.accentGreen;
  Color get uiWarning =>
      uiIsDark ? AppColors.darkWarning : AppColors.accentOrange;

  /// Any category or status colour, adjusted so that an icon or text in it
  /// stays readable on a card in the current mode.
  Color uiAccent(Color color) {
    if (uiIsDark) return Color.lerp(color, AppColors.white, 0.5)!;
    return color.computeLuminance() > 0.3
        ? Color.lerp(color, AppColors.textPrimary, 0.4)!
        : color;
  }
}

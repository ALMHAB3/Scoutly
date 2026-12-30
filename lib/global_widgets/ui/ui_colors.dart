import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';

/// Colours used by the shared UI widgets.
/// Usage: `context.uiInk`, `context.uiSurface`...
extension UiColors on BuildContext {
  /// Page background behind cards.
  Color get uiPageBackground => AppColors.background;

  /// Card / sheet background.
  Color get uiSurface => AppColors.surface;

  /// Card borders and dividers.
  Color get uiBorder => AppColors.border;

  /// Main text.
  Color get uiInk => AppColors.textPrimary;

  /// Secondary text and icons.
  Color get uiMuted => AppColors.textSecondary;

  /// Input fields and quiet boxes inside a card.
  Color get uiField => AppColors.surfaceSecondary;

  /// Light brand tint behind icons and notes.
  Color get uiTint => AppColors.primarySurface;

  /// Brand colour for text and icons. For filled backgrounds under white text
  /// keep [AppColors.primary].
  Color get uiPrimary => AppColors.primary;

  /// Status colours for text and icons.
  Color get uiDanger => AppColors.accentRed;
  Color get uiSuccess => AppColors.accentGreen;
  Color get uiWarning => AppColors.accentOrange;

  /// Any category or status colour, adjusted so that an icon or text in it
  /// stays readable on a card.
  Color uiAccent(Color color) => color.computeLuminance() > 0.3
      ? Color.lerp(color, AppColors.textPrimary, 0.4)!
      : color;
}

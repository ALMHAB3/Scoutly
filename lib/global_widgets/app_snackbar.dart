import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';

import '../core/constants/app_colors.dart';

/// رسائل التطبيق الموحّدة (نجاح/خطأ/تحذير/معلومة)، تظهر كإشعار عائم أعلى
/// الشاشة ويمكن سحبه لإغلاقه. كل الشاشات تمر من هنا.
abstract class AppSnackbar {
  /// Widget tests turn this off (test/flutter_test_config.dart): the toast
  /// library keeps one overlay for the whole run, which each test's fresh
  /// widget tree would leave stale. Tests then get a plain SnackBar with the
  /// same text.
  @visibleForTesting
  static bool useToasts = true;

  static void success(BuildContext context, String message) => _show(
        context,
        message,
        type: ToastificationType.success,
        icon: Icons.check_circle_rounded,
        color: AppColors.accentGreen,
      );

  static void error(BuildContext context, String message) => _show(
        context,
        message,
        type: ToastificationType.error,
        icon: Icons.error_rounded,
        color: AppColors.accentRed,
      );

  static void warning(BuildContext context, String message) => _show(
        context,
        message,
        type: ToastificationType.warning,
        icon: Icons.warning_amber_rounded,
        color: AppColors.accentOrange,
      );

  static void info(BuildContext context, String message) => _show(
        context,
        message,
        type: ToastificationType.info,
        icon: Icons.info_outline_rounded,
        color: AppColors.primary,
      );

  static void _show(
    BuildContext context,
    String message, {
    required ToastificationType type,
    required IconData icon,
    required Color color,
  }) {
    if (!useToasts) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    // One message at a time, like the old snackbar.
    toastification.dismissAll(delayForAnimation: false);
    toastification.show(
      context: context,
      type: type,
      style: ToastificationStyle.flat,
      alignment: Alignment.topCenter,
      direction: Directionality.maybeOf(context),
      autoCloseDuration: const Duration(seconds: 3),
      animationDuration: const Duration(milliseconds: 250),
      title: Text(
        message,
        maxLines: 4,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
          height: 1.35,
        ),
      ),
      icon: Icon(icon, color: color),
      primaryColor: color,
      backgroundColor: AppColors.white,
      borderSide: BorderSide(color: color.withValues(alpha: 0.35)),
      borderRadius: BorderRadius.circular(14),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      boxShadow: [
        BoxShadow(
          color: AppColors.black.withValues(alpha: 0.10),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
      showProgressBar: false,
      closeButton: const ToastCloseButton(showType: CloseButtonShowType.none),
      dragToClose: true,
      closeOnClick: true,
    );
  }
}

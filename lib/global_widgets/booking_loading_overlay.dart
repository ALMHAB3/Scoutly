import 'dart:async';

import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import 'scoutly_loading_indicator.dart';

/// Shared, branded loading treatment for searches and booking saves.
abstract class BookingLoadingOverlay {
  static Future<T> run<T>(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Future<T> Function() action,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    unawaited(showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      barrierColor: AppColors.white.withValues(alpha: 0.84),
      builder: (_) => _BookingLoadingDialog(
        title: title,
        subtitle: subtitle,
      ),
    ));

    try {
      final pending = action();
      await Future.delayed(const Duration(milliseconds: 550));
      return await pending;
    } finally {
      if (navigator.mounted && navigator.canPop()) navigator.pop();
    }
  }
}

class _BookingLoadingDialog extends StatelessWidget {
  final String title;
  final String subtitle;

  const _BookingLoadingDialog({
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ScoutlyLoadingIndicator(width: 132, height: 132),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

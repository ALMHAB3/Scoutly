import 'package:flutter/material.dart';

/// شعار سكاوتلي — أيقونة التطبيق نفسها: الطريق بين البحر والصحراء.
/// الأصل بالحجم الكامل في docs/design/logo/app-icon.png.
class AppLogo extends StatelessWidget {
  /// Side of the square badge.
  final double size;

  const AppLogo({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/app_logo.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      );
}

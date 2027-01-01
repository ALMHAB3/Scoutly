import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/language_button.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../notifications/views/widgets/notification_bell.dart';

/// The greeting over a map of dots, with the button that changes the language
/// and the bell of the notifications.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.topPad});

  /// The height of the status bar.
  final double topPad;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      height: topPad + 190,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.homePrimary,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _DotMapPainter())),
          Positioned(
            left: 20,
            right: 128,
            top: topPad + 24,
            child: Align(
              alignment: Alignment.topLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.greeting,
                    style: const TextStyle(
                        fontSize: 13, color: AppColors.homeGreeting),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      l10n.homeSearchTitle,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: AppColors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 16,
            top: topPad + 18,
            child: const Row(
              textDirection: TextDirection.ltr,
              children: [
                LanguageButton.short(),
                SizedBox(width: 8),
                NotificationBell(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DotMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.white.withAlpha(56);
    final blobs = <Rect>[
      Rect.fromCenter(
          center: Offset(size.width * 0.55, size.height * 0.30),
          width: size.width * 0.28,
          height: size.height * 0.24),
      Rect.fromCenter(
          center: Offset(size.width * 0.74, size.height * 0.36),
          width: size.width * 0.32,
          height: size.height * 0.30),
      Rect.fromCenter(
          center: Offset(size.width * 0.88, size.height * 0.58),
          width: size.width * 0.24,
          height: size.height * 0.26),
      Rect.fromCenter(
          center: Offset(size.width * 0.50, size.height * 0.62),
          width: size.width * 0.16,
          height: size.height * 0.20),
    ];
    const step = 9.0;
    for (final b in blobs) {
      for (double x = b.left; x < b.right; x += step) {
        for (double y = b.top; y < b.bottom; y += step) {
          final dx = (x - b.center.dx) / (b.width / 2);
          final dy = (y - b.center.dy) / (b.height / 2);
          if (dx * dx + dy * dy <= 1) {
            canvas.drawCircle(Offset(x, y), 1.8, paint);
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

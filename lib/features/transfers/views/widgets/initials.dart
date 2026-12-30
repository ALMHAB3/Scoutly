import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';

/// The first letters of the first two names.
String initialsOf(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .where((part) => part.isNotEmpty)
    .take(2)
    .map((part) => part.characters.first.toUpperCase())
    .join();

/// Stands for the driver or the company of a ride.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: 22,
        backgroundColor: AppColors.primary.withValues(alpha: 0.1),
        child: Text(
          initialsOf(name),
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: context.uiPrimary,
          ),
        ),
      );
}

import 'package:flutter/material.dart';

import 'ui_colors.dart';

/// Empty, not-found or error message: what happened, why, and the next step.
/// Pass the next step in [actions]; the first one is the main one.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.actions = const [],
    this.isError = false,
    this.padding = const EdgeInsets.all(24),
  });

  final IconData icon;
  final String title;
  final String? body;
  final List<Widget> actions;
  final bool isError;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? context.uiDanger : context.uiPrimary;
    return Center(
      child: SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: accent),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: context.uiInk,
                ),
              ),
              if (body != null && body!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  body!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: context.uiMuted,
                  ),
                ),
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

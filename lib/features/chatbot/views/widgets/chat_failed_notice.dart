import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';

/// Shown under the user's message when Scoutly AI could not answer it.
class ChatFailedNotice extends StatelessWidget {
  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  const ChatFailedNotice({
    super.key,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 8, 10),
          decoration: BoxDecoration(
            color: AppColors.accentRed.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: AppColors.accentRed.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded,
                  color: context.uiDanger, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(message,
                    style: const TextStyle(fontSize: 13, height: 1.35)),
              ),
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(retryLabel),
              ),
            ],
          ),
        ),
      );
}

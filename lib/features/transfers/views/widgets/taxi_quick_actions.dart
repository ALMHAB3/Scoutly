import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// Call, message and share. Call and message need the driver's number, so
/// they appear only once the partner has added it.
class TaxiQuickActions extends StatelessWidget {
  final String? phone;
  final void Function(String phone) onCall;
  final void Function(String phone) onMessage;
  final VoidCallback onShare;

  const TaxiQuickActions({
    super.key,
    required this.phone,
    required this.onCall,
    required this.onMessage,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final number = phone;
    return Row(
      children: [
        if (number != null) ...[
          Expanded(
            child: _ActionTile(
              key: const ValueKey('taxi-call'),
              icon: Icons.call_rounded,
              label: l10n.taxiCallDriver,
              onTap: () => onCall(number),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ActionTile(
              key: const ValueKey('taxi-message'),
              icon: Icons.chat_bubble_outline_rounded,
              label: l10n.taxiMessageDriver,
              onTap: () => onMessage(number),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: _ActionTile(
            icon: Icons.ios_share_rounded,
            label: l10n.taxiShareRide,
            onTap: onShare,
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionTile(
      {super.key,
      required this.icon,
      required this.label,
      required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: context.uiTint,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: context.uiPrimary),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: context.uiPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

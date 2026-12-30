import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

class FlightTripTypeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const FlightTripTypeChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppColors.primary : context.uiBorder),
        ),
        child: Text(label,
            style: TextStyle(
                color: selected ? AppColors.white : context.uiMuted,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                fontSize: 14)),
      ),
    );
  }
}

class FlightAirportField extends StatelessWidget {
  final String code, city, label;
  final IconData icon;
  final Widget? trailing;
  final VoidCallback onTap;
  const FlightAirportField(
      {required this.code,
      required this.city,
      required this.label,
      required this.icon,
      this.trailing,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: context.uiPrimary, size: 20),
            const SizedBox(width: 14),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: TextStyle(fontSize: 12, color: context.uiMuted)),
              const SizedBox(height: 2),
              Row(children: [
                Text(code,
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: context.uiPrimary)),
                const SizedBox(width: 8),
                Text(city,
                    style: TextStyle(
                        fontSize: 13,
                        color: context.uiInk,
                        fontWeight: FontWeight.w500)),
              ]),
            ]),
            if (trailing != null) ...[
              const Spacer(),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

class FlightDateField extends StatelessWidget {
  final String label;
  final DateTime? date;
  final IconData icon;
  final VoidCallback onTap;
  final AppLocalizations l10n;
  const FlightDateField(
      {required this.label,
      required this.date,
      required this.icon,
      required this.onTap,
      required this.l10n});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AppCard(
        padding: const EdgeInsets.all(14),
        radius: 14,
        shadow: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 12, color: context.uiMuted)),
          const SizedBox(height: 6),
          Row(children: [
            Icon(icon, color: context.uiPrimary, size: 16),
            const SizedBox(width: 6),
            Text(
              date != null
                  ? '${date!.day}/${date!.month}/${date!.year}'
                  : l10n.flightSelectDate,
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: date != null ? null : context.uiMuted),
            ),
          ]),
        ]),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// "1 Route — 2 Car — 3 Payment" progress pill.
class TaxiSteps extends StatelessWidget {
  final int current;
  const TaxiSteps({super.key, required this.current});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = [l10n.taxiStepRoute, l10n.taxiStepCar, l10n.taxiStepPayment];
    return AppCard(
      radius: 30,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // When the labels don't fit, only the current step keeps its own.
          const style = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800);
          final textWidth = labels.fold<double>(
            0,
            (sum, label) =>
                sum +
                (TextPainter(
                  text: TextSpan(text: label, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout())
                    .width,
          );
          final allLabels = textWidth + labels.length * (22 + 5) + 2 * 28 <=
              constraints.maxWidth;
          return Row(
            children: [
              for (var i = 0; i < labels.length; i++) ...[
                if (i > 0)
                  Expanded(
                    child: Container(
                      height: 2,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      color:
                          i <= current ? AppColors.primary : context.uiBorder,
                    ),
                  ),
                _StepDot(
                    number: i + 1, done: i < current, active: i == current),
                if (allLabels || i == current) ...[
                  const SizedBox(width: 5),
                  Text(
                    labels[i],
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          i == current ? FontWeight.w800 : FontWeight.w500,
                      color: i == current ? context.uiInk : context.uiMuted,
                    ),
                  ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  final int number;
  final bool done;
  final bool active;
  const _StepDot(
      {required this.number, required this.done, required this.active});

  @override
  Widget build(BuildContext context) {
    final filled = done || active;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? AppColors.primary : context.uiBorder,
      ),
      child: done
          ? const Icon(Icons.check_rounded, size: 14, color: AppColors.white)
          : Text(
              '$number',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: filled ? AppColors.white : context.uiMuted,
              ),
            ),
    );
  }
}

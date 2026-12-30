import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';

/// Route summary at the top of "How would you like to pay?".
class TaxiRouteSummary extends StatelessWidget {
  final String from;
  final String to;
  final String? distance;
  final String? duration;

  const TaxiRouteSummary({
    super.key,
    required this.from,
    required this.to,
    this.distance,
    this.duration,
  });

  @override
  Widget build(BuildContext context) {
    Widget stop(Color color, String text) => Row(
          children: [
            Icon(Icons.radio_button_checked_rounded, size: 16, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: context.uiInk,
                ),
              ),
            ),
          ],
        );
    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                stop(AppColors.primary, from),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 7),
                  child:
                      Container(width: 2, height: 14, color: context.uiBorder),
                ),
                stop(AppColors.accentRed, to),
              ],
            ),
          ),
          if (distance != null) ...[
            Container(
              width: 1,
              height: 44,
              margin: const EdgeInsets.symmetric(horizontal: 14),
              color: context.uiBorder,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  distance!,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: context.uiInk,
                  ),
                ),
                if (duration != null)
                  Text(duration!,
                      style: TextStyle(fontSize: 12, color: context.uiMuted)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

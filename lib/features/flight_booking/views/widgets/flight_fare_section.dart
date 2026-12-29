import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/flight_details_view_model.dart';
import '../flight_labels.dart';
import 'flight_checkout_widgets.dart';
import 'flight_seat_widgets.dart';

/// The classes to choose from, and the extras.
class FlightFareSection extends StatelessWidget {
  const FlightFareSection(this.details, {super.key});

  final FlightDetailsViewModel details;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = CheckoutLabels(l10n);
    final map = details.seatMap;
    final fares = map?.fares ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(labels.chooseYourFare,
            style: TextStyle(
                color: context.uiInk,
                fontSize: 22,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 3),
        Text(labels.fareSubheading,
            style: TextStyle(color: context.uiMuted, fontSize: 12)),
        const SizedBox(height: 15),
        if (fares.isEmpty)
          CheckoutEmptyPanel(message: labels.noFareData)
        else
          LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              final columns = constraints.maxWidth < 350 ? 1 : 3;
              final width =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final fare in fares)
                    SizedBox(
                      width: width,
                      child: _FareChoiceCard(
                        key: ValueKey('fare-${fare.id}'),
                        title: labels.fareForClass(fare.id),
                        price: formatPrice(context, fare.price),
                        caption: '${labels.perTraveler}\n'
                            '${l10n.seatsLeft(fare.availableSeats)}',
                        selected: fare.id == details.fare?.id,
                        enabled: details.canChoose(fare),
                        onTap: () => details.selectFare(fare),
                      ),
                    ),
                ],
              );
            },
          ),
        if (map != null && map.extras.isNotEmpty) ...[
          const SizedBox(height: 14),
          FlightExtrasPanel(
            extras: map.extras,
            selectedExtras: details.extras,
            enabled: !details.isSubmitting && !details.isRefreshing,
            onChanged: details.setExtra,
          ),
        ],
      ],
    );
  }
}

class _FareChoiceCard extends StatelessWidget {
  final String title;
  final String price;
  final String caption;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _FareChoiceCard({
    super.key,
    required this.title,
    required this.price,
    required this.caption,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(13),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 90),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: selected ? context.uiTint : context.uiSurface,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                  color: selected ? AppColors.primary : context.uiBorder,
                  width: selected ? 1.5 : 1),
            ),
            child: Opacity(
              opacity: enabled || selected ? 1 : 0.5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: context.uiInk,
                                fontWeight: FontWeight.w700,
                                fontSize: 12)),
                      ),
                      Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_outlined,
                        color: selected ? context.uiPrimary : context.uiBorder,
                        size: 17,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    alignment: AlignmentDirectional.centerStart,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      price,
                      style: TextStyle(
                          color: context.uiInk,
                          fontWeight: FontWeight.w800,
                          fontSize: 16),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    caption,
                    maxLines: 2,
                    style: TextStyle(color: context.uiMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

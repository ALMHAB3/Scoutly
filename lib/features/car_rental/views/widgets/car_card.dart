import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/car_model.dart';
import '../car_labels.dart';
import 'car_widgets.dart';

/// A car in the list, with its price per day.
class CarCard extends StatelessWidget {
  final CarModel car;
  final CarLabels labels;
  final VoidCallback onTap;

  const CarCard({
    super.key,
    required this.car,
    required this.labels,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = '${car.brand} ${car.model}'.trim();
    final partner = car.partnerName?.trim() ?? '';
    return Semantics(
      button: true,
      label:
          '$name, ${carPriceText(context, car.pricePerDay, suffix: labels.perDay)}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  CarPhoto(
                    car: car,
                    height: 170,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                  ),
                  PositionedDirectional(
                    top: 12,
                    end: 12,
                    child: AppRatingBadge(rating: car.rating),
                  ),
                  if (car.distanceMeters != null)
                    PositionedDirectional(
                      top: 12,
                      start: 12,
                      child: _Pill(
                        icon: Icons.near_me_rounded,
                        text: labels.kmAway(car.distanceMeters!),
                      ),
                    ),
                ],
              ),
              if ((car.photoCredit ?? '').isNotEmpty &&
                  (car.photoLicence ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 0),
                  child: Text(
                    'Photo: ${car.photoCredit} (${car.photoLicence})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: context.uiInk,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                carSpecLine(labels, car, full: false),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.uiMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        CarDailyPrice(car: car, labels: labels, fontSize: 16),
                      ],
                    ),
                    if (partner.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Divider(height: 1, color: context.uiBorder),
                      const SizedBox(height: 10),
                      CarProviderLine(car: car, labels: labels),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Pill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: context.uiSurface,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.08),
              blurRadius: 8,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: context.uiPrimary),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: context.uiInk,
              ),
            ),
          ],
        ),
      );
}

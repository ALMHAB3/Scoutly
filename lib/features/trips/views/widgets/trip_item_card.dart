import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/city_names.dart';
import '../../../../core/utils/date_time_utils.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../core/utils/money_format.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/trip_item.dart';
import '../../../../global_widgets/ui/ui.dart';

extension TripKindStyle on TripKind {
  IconData get icon => switch (this) {
        TripKind.flight => Icons.flight_rounded,
        TripKind.hotel => Icons.hotel_rounded,
        TripKind.car => Icons.directions_car_rounded,
        TripKind.tour => Icons.local_activity_rounded,
        TripKind.transfer => Icons.local_taxi_rounded,
      };

  Color get color => switch (this) {
        TripKind.flight => AppColors.primary,
        TripKind.hotel => AppColors.accentTeal,
        TripKind.car => AppColors.accentOrange,
        TripKind.tour => AppColors.accentPurple,
        TripKind.transfer => AppColors.accentTeal,
      };

  String label(AppLocalizations l10n) => switch (this) {
        TripKind.flight => l10n.tripsKindFlight,
        TripKind.hotel => l10n.tripsKindHotel,
        TripKind.car => l10n.tripsKindCar,
        TripKind.tour => l10n.tripsKindTour,
        TripKind.transfer => l10n.tripsKindTransfer,
      };
}

extension TripTabStyle on TripTab {
  Color get color => switch (this) {
        TripTab.upcoming => AppColors.primary,
        TripTab.active => AppColors.accentGreen,
        TripTab.completed => AppColors.textSecondary,
        TripTab.cancelled => AppColors.accentRed,
      };

  String label(AppLocalizations l10n) => switch (this) {
        TripTab.upcoming => l10n.upcoming,
        TripTab.active => l10n.tripsTabActive,
        TripTab.completed => l10n.completed,
        TripTab.cancelled => l10n.cancelled,
      };
}

class TripItemCard extends StatelessWidget {
  final TripItem item;
  final bool isDark;
  final AppLocalizations l10n;
  final VoidCallback onTap;

  const TripItemCard({
    super.key,
    required this.item,
    required this.isDark,
    required this.l10n,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    final kind = item.kind;
    final dates = item.end.difference(item.start).inHours < 24 &&
            item.start.day == item.end.day
        ? DateTimeUtils.formatDate(item.start, locale: locale)
        : '${DateTimeUtils.formatShortDate(item.start, locale: locale)} - ${DateTimeUtils.formatDate(item.end, locale: locale)}';

    return Opacity(
      opacity: item.status == TripTab.cancelled ? 0.8 : 1,
      child: GestureDetector(
        onTap: onTap,
        child: AppCard(
          margin: const EdgeInsets.only(bottom: 14),
          padding: EdgeInsets.zero,
          radius: 18,
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 120,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColorFiltered(
                      colorFilter: item.status == TripTab.completed ||
                              item.status == TripTab.cancelled
                          ? const ColorFilter.mode(
                              AppColors.grey, BlendMode.saturation)
                          : const ColorFilter.mode(
                              AppColors.transparent, BlendMode.dst),
                      child: AppNetworkImage(
                        url: item.imageUrl,
                        fallbackIcon: kind.icon,
                        fallbackGradient: LinearGradient(
                          colors: [
                            kind.color,
                            kind.color.withValues(alpha: 0.6)
                          ],
                        ),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            AppColors.overlayMedium,
                            AppColors.overlayClear
                          ],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 10,
                      start: 10,
                      child: _Pill(
                        icon: kind.icon,
                        text: kind.label(l10n),
                        color: AppColors.black.withValues(alpha: 0.5),
                      ),
                    ),
                    PositionedDirectional(
                      top: 10,
                      end: 10,
                      child: _Pill(
                        text: item.status.label(l10n),
                        color: item.status.color.withValues(alpha: 0.95),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tripDisplayTitle(item, l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 16)),
                    if (item.isSimulated) ...[
                      const SizedBox(height: 7),
                      _Pill(
                        text: l10n.flightSimulationBadge,
                        color: AppColors.primary,
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.uiMuted, fontSize: 12)),
                    if (item.flight?.selectedSeats.isNotEmpty == true) ...[
                      const SizedBox(height: 5),
                      Text(
                        '${l10n.tripSeatsLabel}: ${item.flight!.selectedSeats.join(', ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.uiMuted, fontSize: 12),
                      ),
                    ],
                    if (item.flight?.extras.isNotEmpty == true) ...[
                      const SizedBox(height: 3),
                      Text(
                        '${l10n.tripExtrasLabel}: ${item.flight!.extras.join(', ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: context.uiMuted, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(children: [
                      Icon(Icons.calendar_today_outlined,
                          size: 13, color: context.uiMuted),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(dates,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: context.uiMuted)),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Divider(
                        height: 1,
                        color:
                            isDark ? AppColors.darkBorder : context.uiBorder),
                    const SizedBox(height: 10),
                    Row(children: [
                      if (item.reference != null && item.reference!.isNotEmpty)
                        Expanded(
                          child: Text(
                              '${l10n.tripsRefLabel}: ${item.reference}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12,
                                  letterSpacing: 0.4,
                                  color: context.uiMuted)),
                        )
                      else
                        const Spacer(),
                      if (item.price != null)
                        if (item.priceCurrencyCode.toUpperCase() == 'LYD' ||
                            item.priceCurrencyCode.toUpperCase() != 'USD')
                          // Paid in another currency (LYD, EUR...): show it
                          // as paid, never relabelled as dollars.
                          Text(
                              formatProviderMoney(
                                item.price!,
                                item.priceCurrencyCode,
                                locale: Localizations.localeOf(context)
                                    .languageCode,
                              ),
                              style: _tripPriceStyle(context))
                        else
                          // Same amount and currency as the ticket shows.
                          CurrencyAmountText(
                            amount: item.price!,
                            decimalDigits: 2,
                            style: _tripPriceStyle(context),
                          ),
                    ]),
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
  final IconData? icon;
  final String text;
  final Color color;
  const _Pill({this.icon, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration:
            BoxDecoration(color: color, borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: AppColors.white),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: const TextStyle(
                  color: AppColors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
        ]),
      );
}

/// A flight's route in the app's language; other trips keep their own title.
String tripDisplayTitle(TripItem item, AppLocalizations l10n) {
  final flight = item.flight;
  if (item.kind != TripKind.flight || flight == null) return item.title;
  return l10n.flightRouteTitle(
    localizedCityName(flight.originCity, l10n),
    localizedCityName(flight.destinationCity, l10n),
  );
}

TextStyle _tripPriceStyle(BuildContext context) => TextStyle(
    fontWeight: FontWeight.w800, fontSize: 16, color: context.uiPrimary);

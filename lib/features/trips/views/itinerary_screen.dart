import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/booking_model.dart';
import '../../../routes/app_routes.dart';
import '../view_models/itinerary_view_model.dart';

/// All coming flights and bookings, day by day.
class ItineraryScreen extends StatelessWidget {
  const ItineraryScreen({super.key, this.create = ItineraryViewModel.new});

  final ItineraryViewModel Function() create;

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => create()..reload(),
        builder: _page,
      );

  static (IconData, Color) _styleOf(BookingType? type) => switch (type) {
        null => (Icons.flight_takeoff_rounded, AppColors.primary),
        BookingType.hotel => (Icons.hotel_rounded, AppColors.primary),
        BookingType.car => (
            Icons.directions_car_rounded,
            AppColors.accentOrange
          ),
        BookingType.attraction => (
            Icons.local_activity_rounded,
            AppColors.accentPurple
          ),
        BookingType.package => (
            Icons.card_travel_rounded,
            AppColors.accentGreen
          ),
        BookingType.visa => (
            Icons.assignment_ind_rounded,
            AppColors.accentOrange
          ),
      };

  Widget _page(BuildContext context, ItineraryViewModel itinerary) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final error = itinerary.error;
    final entries = itinerary.items ?? const [];

    return Scaffold(
      appBar: AppBar(title: Text(l10n.itineraryTitle)),
      body: itinerary.isReading
          ? const Center(child: ScoutlyLoadingIndicator())
          : ScoutlyRefreshIndicator(
              onRefresh: itinerary.refresh,
              child: error != null
                  ? PullableState(
                      child: AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: error,
                      actions: [
                        AppButton.label(
                          text: l10n.retry,
                          expand: false,
                          onPressed: itinerary.reload,
                        ),
                      ],
                    ))
                  : entries.isEmpty
                      ? PullableState(
                          child: AppEmptyState(
                          icon: Icons.map_outlined,
                          title: l10n.itineraryEmpty,
                          actions: [
                            AppButton.label(
                              text: l10n.searchFlightsBtn,
                              expand: false,
                              onPressed: () => Navigator.pushNamed(
                                  context, AppRoutes.searchFlights),
                            ),
                          ],
                        ))
                      : ListView.builder(
                          padding: const EdgeInsets.all(20),
                          itemCount: entries.length,
                          itemBuilder: (_, i) {
                            final item = entries[i];
                            final (icon, color) = _styleOf(item.type);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (itinerary.startsDay(i)) ...[
                                  if (i != 0) const SizedBox(height: 12),
                                  Text(
                                    DateTimeUtils.formatDate(item.date,
                                        locale: locale),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: context.uiMuted),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Column(children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                            color:
                                                color.withValues(alpha: 0.12),
                                            shape: BoxShape.circle),
                                        child: Icon(icon,
                                            size: 17,
                                            color: context.uiAccent(color)),
                                      ),
                                      if (i != entries.length - 1)
                                        Container(
                                            width: 2,
                                            height: 40,
                                            color: context.uiBorder),
                                    ]),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 20),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(item.title,
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 14)),
                                            const SizedBox(height: 3),
                                            Text(item.subtitle,
                                                style: TextStyle(
                                                    color: context.uiMuted,
                                                    fontSize: 12.5)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
            ),
    );
  }
}

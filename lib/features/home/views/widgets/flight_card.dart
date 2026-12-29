import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/tour/app_tour.dart';
import '../../../../core/utils/city_names.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../../../flight_booking/presentation/widgets/flexible_flight_dates_button.dart';
import '../../view_models/flight_card_view_model.dart';
import 'airport_picker_sheet.dart';

/// The flight search on the home page.
class FlightCard extends StatelessWidget {
  const FlightCard({super.key, required this.card, required this.onSearch});

  final FlightCardViewModel card;
  final VoidCallback onSearch;

  Future<void> _pickAirport(BuildContext context,
      {required bool origin}) async {
    final airport = await showAirportPicker(context, card.airports);
    if (airport == null || card.isDisposed) return;
    if (origin) {
      card.origin = airport;
    } else {
      card.destination = airport;
    }
  }

  Future<void> _pickDate(BuildContext context,
      {required bool departure}) async {
    final day = await showDatePicker(
      context: context,
      initialDate: departure ? card.departureDate : card.returnDate,
      firstDate: departure ? DateTime.now() : card.departureDate,
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (day == null || card.isDisposed) return;
    if (departure) {
      card.departureDate = day;
    } else {
      card.returnDate = day;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dates = MaterialLocalizations.of(context);
    final roundTrip = card.isRoundTrip;
    final flexible = card.flexible;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.uiSurface,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withAlpha(12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // One way / Round trip
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: context.uiField,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _TripTab(
                    label: l10n.oneWay,
                    selected: !roundTrip,
                    onTap: () => card.isRoundTrip = false,
                  ),
                ),
                Expanded(
                  child: _TripTab(
                    label: l10n.roundTrip,
                    selected: roundTrip,
                    onTap: () => card.isRoundTrip = true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // From / To
          Stack(
            children: [
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 54),
                    child: _AirportRow(
                      caption: l10n.from,
                      code: card.origin.code,
                      name: _cityName(card.origin, l10n),
                      filledDot: false,
                      onTap: () => _pickAirport(context, origin: true),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 54, 8),
                    child: Divider(height: 1, color: context.uiBorder),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 54),
                    child: _AirportRow(
                      caption: l10n.to,
                      code: card.destination.code,
                      name: _cityName(card.destination, l10n),
                      filledDot: true,
                      onTap: () => _pickAirport(context, origin: false),
                    ),
                  ),
                ],
              ),
              PositionedDirectional(
                end: 0,
                top: 0,
                bottom: 0,
                child: Center(
                  child: Material(
                    color: AppColors.homePrimary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: card.swap,
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(Icons.swap_vert_rounded,
                            color: AppColors.white, size: 22),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Dates
          Row(
            children: [
              Expanded(
                child: _SelectField(
                  label: l10n.departureDate,
                  icon: Icons.calendar_today_outlined,
                  value: flexible == null
                      ? dates.formatMediumDate(card.departureDate)
                      : l10n.flightFlexibleButton,
                  onTap: () => _pickDate(context, departure: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SelectField(
                  label: flexible != null && roundTrip
                      ? l10n.flightDuration
                      : l10n.returnDate,
                  icon: Icons.calendar_today_outlined,
                  value: !roundTrip
                      ? '—'
                      : flexible != null
                          ? '${flexible.tripDurationDays} ${l10n.flightDays}'
                          : dates.formatMediumDate(card.returnDate),
                  onTap: roundTrip
                      ? () => _pickDate(context, departure: false)
                      : null,
                ),
              ),
            ],
          ),
          FlexibleFlightDatesButton(
            selection: flexible,
            onChanged: (selection) => card.flexible = selection,
            compact: false,
          ),
          const SizedBox(height: 14),

          // Search Flight
          TourTarget(
            tourKey: AppTour.search,
            title: l10n.tourSearchTitle,
            body: l10n.tourSearchBody,
            radius: 26,
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: AppButton.icon(
                onPressed: card.isSearching ? null : onSearch,
                icon: card.isSearching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: ScoutlyLoadingIndicator(color: AppColors.white),
                      )
                    : const Icon(Icons.search_rounded, size: 20),
                label: Text(
                  l10n.searchFlightsBtn,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.homePrimary,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _cityName(AirportOption airport, AppLocalizations l10n) =>
    localizedCityName(
        airportCityName(airport.code, l10n) ?? airport.city, l10n);

class _TripTab extends StatelessWidget {
  const _TripTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 13),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? context.uiSurface : AppColors.transparent,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.homePrimary : AppColors.transparent,
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: selected ? context.uiPrimary : context.uiInk,
          ),
        ),
      ),
    );
  }
}

class _AirportRow extends StatelessWidget {
  const _AirportRow({
    required this.caption,
    required this.code,
    required this.name,
    required this.filledDot,
    required this.onTap,
  });

  final String caption, code, name;
  final bool filledDot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: filledDot ? context.uiInk : context.uiSurface,
                shape: BoxShape.circle,
                border: filledDot
                    ? null
                    : Border.all(color: context.uiPrimary, width: 3),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    caption,
                    style: TextStyle(fontSize: 12, color: context.uiMuted),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        code,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: context.uiInk,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.uiMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: context.uiField,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: context.uiMuted),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(icon, size: 16, color: context.uiPrimary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.uiInk,
                    ),
                  ),
                ),
                Icon(Icons.keyboard_arrow_down_rounded,
                    size: 18, color: context.uiMuted),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

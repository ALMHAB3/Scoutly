import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:latlong2/latlong.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/google_maps_links.dart';
import '../../../../global_widgets/ui/numbered_route_map.dart';
import '../../../../global_widgets/ui/road_route_layer.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/itinerary_plan.dart';

/// The day plan made by the server: times, stops, travel, warnings and the
/// reason for each place. Same look as the package card.
class ItineraryPlanCard extends StatelessWidget {
  final ItineraryPlan plan;

  /// Tests turn the map tiles off and supply the route.
  final bool showTiles;
  final RoadRouteLoader? routeLoader;

  const ItineraryPlanCard({
    super.key,
    required this.plan,
    this.showTiles = true,
    this.routeLoader,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final warnings = plan.warnings(language);
    final leftOut = plan.leftOut(language);
    return Container(
      key: const ValueKey('itinerary-plan-card'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: AppColors.skyGradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.25),
              blurRadius: 18,
              offset: const Offset(0, 8))
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              children: [
                const Icon(Icons.map_rounded, color: AppColors.white, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.chatItineraryTitle(plan.city(language)),
                          style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.white)),
                      _Line(l10n.planSummary(plan.days.length, plan.stopCount,
                          plan.travelMinutes)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(color: AppColors.white.withValues(alpha: 0.2), height: 1),
          for (final day in plan.days)
            _DayBox(
              day: day,
              plan: plan,
              showTiles: showTiles,
              routeLoader: routeLoader,
            ),
          if (warnings.isNotEmpty)
            _Box(
              children: [
                for (final warning in warnings)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline_rounded,
                            color: AppColors.white, size: 16),
                        const SizedBox(width: 8),
                        Expanded(child: _Line(warning)),
                      ],
                    ),
                  ),
              ],
            ),
          if (leftOut.isNotEmpty)
            _Box(
              children: [
                _Expandable(
                  label: l10n.planLeftOut(leftOut.length),
                  children: [
                    for (final (name, reason) in leftOut)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _Line('$name: $reason'),
                      ),
                  ],
                ),
              ],
            ),
          if (plan.attribution != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: _Line(plan.attribution!),
            ),
        ],
      ),
    );
  }
}

class _DayBox extends StatefulWidget {
  final ItineraryDay day;
  final ItineraryPlan plan;
  final bool showTiles;
  final RoadRouteLoader? routeLoader;

  const _DayBox({
    required this.day,
    required this.plan,
    required this.showTiles,
    required this.routeLoader,
  });

  @override
  State<_DayBox> createState() => _DayBoxState();
}

class _DayBoxState extends State<_DayBox> {
  bool _mapShown = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final day = widget.day;
    final start = widget.plan.start;
    final title = l10n.chatItineraryDayFallback(day.number);
    return _Box(
      children: [
        Text(
          day.date == null
              ? title
              : '$title · ${DateFormat.yMMMEd(language).format(day.date!)}',
          style: const TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.w700,
              fontSize: 14),
        ),
        for (final (i, stop) in day.stops.indexed)
          _StopRow(
            number: i + 1,
            stop: stop,
            estimated: widget.plan.travelTimesEstimated,
          ),
        AppButton.icon(
          key: ValueKey('plan-map-${day.number}'),
          onPressed: () => setState(() => _mapShown = !_mapShown),
          variant: AppButtonVariant.secondary,
          icon: Icon(_mapShown ? Icons.map_outlined : Icons.route_rounded,
              color: AppColors.white, size: 18),
          label: Text(_mapShown ? l10n.planHideMap : l10n.planShowMap,
              style: const TextStyle(color: AppColors.white)),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: AppColors.white.withValues(alpha: 0.5)),
            minimumSize: const Size(double.infinity, 48),
          ),
        ),
        const SizedBox(height: 8),
        AppButton.icon(
          key: ValueKey('plan-navigate-${day.number}'),
          onPressed: () => openGoogleMaps(
            context,
            googleMapsRoute([
              for (final stop in day.stops)
                (latitude: stop.latitude, longitude: stop.longitude),
            ])!,
          ),
          variant: AppButtonVariant.secondary,
          icon: const Icon(Icons.navigation_rounded,
              color: AppColors.white, size: 18),
          label: Text(l10n.planNavigateDay,
              style: const TextStyle(color: AppColors.white)),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: AppColors.white.withValues(alpha: 0.5)),
            minimumSize: const Size(double.infinity, 48),
          ),
        ),
        if (_mapShown)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 240,
                child: NumberedRouteMap(
                  showTiles: widget.showTiles,
                  routeLoader: widget.routeLoader,
                  points: [
                    if (start != null)
                      RoutePoint(
                          name: l10n.planStart,
                          position: LatLng(start.$1, start.$2)),
                    for (final (i, stop) in day.stops.indexed)
                      RoutePoint(
                          number: i + 1,
                          name: stop.name(language),
                          position: LatLng(stop.latitude, stop.longitude)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _StopRow extends StatelessWidget {
  final int number;
  final ItineraryStop stop;
  final bool estimated;

  const _StopRow({
    required this.number,
    required this.stop,
    required this.estimated,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final km = stop.travelKm.toStringAsFixed(1);
    final hoursText = stop.hoursText;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RouteNumberDot(number),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(stop.name(language),
                    style: const TextStyle(
                        color: AppColors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14)),
                // Kept left-to-right so the times read in order in Arabic.
                _Line('\u2066${stop.visitStart} – ${stop.departure}\u2069',
                    bold: true),
                _Line(estimated
                    ? l10n.planTravelEstimated(stop.travelMinutes, km)
                    : l10n.planTravel(stop.travelMinutes, km)),
                if (stop.visitStart != stop.arrival)
                  _Line(l10n.planWaits('\u2066${stop.arrival}\u2069')),
                if (hoursText != null && hoursText.isNotEmpty)
                  _Line(l10n.planHoursListed(hoursText)),
                if (stop.entryFee != null)
                  _Line(l10n.planEntryFee('${stop.entryFee}')),
                _Line(stop.hoursConfirmed
                    ? l10n.planHoursChecked
                    : l10n.planHoursUnknown),
                _Expandable(
                  key: ValueKey('plan-why-${stop.id}'),
                  label: l10n.planWhy,
                  children: [
                    _Line(stop.reason(language)),
                    const SizedBox(height: 6),
                    for (final (part, points, most) in stop.scoreParts)
                      _ScoreLine(
                          label: _partLabel(l10n, part),
                          points: points,
                          most: most),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _partLabel(AppLocalizations l10n, String part) =>
      switch (part) {
        'interest' => l10n.planScoreInterest,
        'proximity' => l10n.planScoreProximity,
        'quality' => l10n.planScoreQuality,
        'budget' => l10n.planScoreBudget,
        _ => l10n.planScoreVariety,
      };
}

class _ScoreLine extends StatelessWidget {
  final String label;
  final int? points;
  final int most;

  const _ScoreLine(
      {required this.label, required this.points, required this.most});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Expanded(child: _Line(label)),
            _Line(
              points == null
                  ? AppLocalizations.of(context).planScoreNoData
                  : '\u2066$points / $most\u2069',
              bold: true,
            ),
          ],
        ),
      );
}

/// A line that opens and closes its [children]; 48 px high for touch.
class _Expandable extends StatefulWidget {
  final String label;
  final List<Widget> children;

  const _Expandable({super.key, required this.label, required this.children});

  @override
  State<_Expandable> createState() => _ExpandableState();
}

class _ExpandableState extends State<_Expandable> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _open = !_open),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    Expanded(child: _Line(widget.label, bold: true)),
                    Icon(
                        _open
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: AppColors.white,
                        size: 20),
                  ],
                ),
              ),
            ),
          ),
          if (_open) ...widget.children,
        ],
      );
}

class _Box extends StatelessWidget {
  final List<Widget> children;
  const _Box({required this.children});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
}

class _Line extends StatelessWidget {
  final String text;
  final bool bold;
  const _Line(this.text, {this.bold = false});

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          color: AppColors.white.withValues(alpha: bold ? 1 : 0.9),
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          fontSize: 12,
          height: 1.5,
        ),
      );
}

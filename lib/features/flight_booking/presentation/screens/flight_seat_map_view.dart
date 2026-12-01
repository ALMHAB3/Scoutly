import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

/// Cabin rows are the actual aircraft row numbers supplied by the seat API.
/// The whole cabin is drawn top to bottom like an airline seat map: one line
/// per row, seats on both sides of the aisle and the row number in the
/// aisle. Seat letters always read left to right (A on the left), also in
/// Arabic, as on the aircraft.
class FlightSeatMapView extends StatelessWidget {
  final List<int> rows;
  final List<String> seatLetters;
  final Set<int> extraLegroomRows;
  final Set<String> occupiedSeats;
  final Set<String> selectedSeats;
  final bool showPassengerNumbers;

  /// Optional seat → traveler number. When given, numbers follow the
  /// traveler order instead of the order the seats were tapped.
  final Map<String, int>? seatNumbers;
  final bool enabled;
  final ValueChanged<String> onSeatTap;

  const FlightSeatMapView({
    super.key,
    required this.rows,
    required this.seatLetters,
    required this.extraLegroomRows,
    required this.occupiedSeats,
    required this.selectedSeats,
    this.showPassengerNumbers = false,
    this.seatNumbers,
    required this.enabled,
    required this.onSeatTap,
  });

  static const double _aisleWidth = 30;
  static const double _seatGap = 4;

  @override
  Widget build(BuildContext context) {
    // Seat groups between aisles: 2-2 and 3-3 jets have one aisle,
    // 2-4-2 wide-bodies (A330, A300) have two.
    final sizes = seatLetters.length == 8
        ? const [2, 4, 2]
        : [
            seatLetters.length ~/ 2,
            seatLetters.length - seatLetters.length ~/ 2
          ];
    final groups = <List<String>>[];
    var start = 0;
    for (final size in sizes) {
      groups.add(seatLetters.sublist(start, start + size));
      start += size;
    }
    final aisles = groups.length - 1;
    final selectedSeatNumbers = <String, int>{...?seatNumbers};
    if (seatNumbers == null) {
      var passengerNumber = 1;
      for (final seat in selectedSeats) {
        selectedSeatNumbers[seat] = passengerNumber++;
      }
    }

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: aisles > 1 ? 460 : 380),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.white,
              // Aircraft nose at the top of the cabin.
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(140),
                bottom: Radius.circular(28),
              ),
              border: Border.all(color: AppColors.seatLine, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.seatNavy.withValues(alpha: .035),
                  blurRadius: 18,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(12, 64, 12, 20),
            child: LayoutBuilder(builder: (context, constraints) {
              final aisleWidth = aisles > 1 ? 22.0 : _aisleWidth;
              final seatSize = math.min(
                42.0,
                (constraints.maxWidth - aisleWidth * aisles) /
                        seatLetters.length -
                    _seatGap,
              );
              Widget seat(int row, String letter) => Padding(
                    padding: const EdgeInsets.all(_seatGap / 2),
                    child: _SeatTile(
                      seatId: '$row$letter',
                      letter: letter,
                      size: seatSize,
                      premium: extraLegroomRows.contains(row),
                      occupied: occupiedSeats.contains('$row$letter'),
                      selected: selectedSeats.contains('$row$letter'),
                      passengerNumber: showPassengerNumbers
                          ? selectedSeatNumbers['$row$letter']
                          : null,
                      enabled: enabled,
                      onTap: onSeatTap,
                    ),
                  );
              Widget letterHeader(String letter) => SizedBox(
                    width: seatSize + _seatGap,
                    child: Text(letter,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: AppColors.seatMapMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w800)),
                  );
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final (index, group) in groups.indexed) ...[
                        if (index > 0) SizedBox(width: aisleWidth),
                        for (final letter in group) letterHeader(letter),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (final row in rows) ...[
                    // Extra-legroom rows sit behind a little more space,
                    // like exit rows on the aircraft.
                    if (extraLegroomRows.contains(row) && row != rows.first)
                      const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final (index, group) in groups.indexed) ...[
                          // The row number sits in each aisle.
                          if (index > 0)
                            SizedBox(
                              width: aisleWidth,
                              child: Text('$row',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: AppColors.seatMapMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700)),
                            ),
                          for (final letter in group) seat(row, letter),
                        ],
                      ],
                    ),
                  ],
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _SeatTile extends StatelessWidget {
  final String seatId;
  final String letter;
  final double size;
  final bool premium;
  final bool occupied;
  final bool selected;
  final int? passengerNumber;
  final bool enabled;
  final ValueChanged<String> onTap;

  const _SeatTile({
    required this.seatId,
    required this.letter,
    required this.size,
    required this.premium,
    required this.occupied,
    required this.selected,
    required this.passengerNumber,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final canSelect = enabled && (!occupied || selected);
    final fill = selected
        ? AppColors.primary
        : occupied
            ? AppColors.seatTaken
            : premium
                ? AppColors.white
                : AppColors.white;
    final edge = selected
        ? AppColors.primary
        : premium && !occupied
            ? AppColors.seatNavy
            : occupied
                ? AppColors.transparent
                : AppColors.border;
    final foreground = selected
        ? AppColors.white
        : occupied
            ? AppColors.seatTakenText
            : AppColors.seatMapInk;
    return Semantics(
      key: ValueKey('seat-$seatId'),
      button: true,
      enabled: canSelect,
      selected: selected,
      label: _seatSemanticLabel(context),
      child: SizedBox(
        width: size,
        height: size,
        child: Material(
          color: fill,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            onTap: canSelect ? () => onTap(seatId) : null,
            borderRadius: BorderRadius.circular(11),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: edge, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Stack(
                children: [
                  if (occupied && !selected)
                    Center(
                      child: Icon(Icons.close_rounded,
                          size: size * 0.5, color: foreground),
                    ),
                  Center(
                    child: Text(
                      occupied && !selected ? '' : letter,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (selected && passengerNumber != null)
                    PositionedDirectional(
                      top: 1,
                      end: 3,
                      child: Text(
                        '$passengerNumber',
                        style: TextStyle(
                          color: AppColors.white.withValues(alpha: 0.78),
                          fontSize: 7,
                          height: 1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _seatSemanticLabel(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    if (isArabic) {
      final status = selected
          ? passengerNumber == null
              ? 'مقعدك'
              : 'مقعد الراكب $passengerNumber'
          : occupied
              ? 'محجوز'
              : premium
                  ? 'مساحة إضافية للأرجل، متاح'
                  : 'متاح';
      return 'المقعد $seatId، $status';
    }
    final status = selected
        ? passengerNumber == null
            ? 'your seat'
            : 'passenger $passengerNumber seat'
        : occupied
            ? 'taken'
            : premium
                ? 'extra legroom, available'
                : 'available';
    return 'Seat $seatId, $status';
  }
}

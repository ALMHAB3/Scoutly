import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_checkout_passenger.dart';
import '../../view_models/flight_details_view_model.dart';
import '../../view_models/flight_traveler.dart';
import '../flight_labels.dart';
import 'flight_checkout_widgets.dart';
import 'flight_traveler_card.dart';

/// How many travel, and the details of each.
class FlightTravelersSection extends StatelessWidget {
  const FlightTravelersSection(this.details,
      {super.key, required this.keyOf, required this.onUseSavedPassport});

  final FlightDetailsViewModel details;

  /// Names a field, so that the page can scroll to it.
  final FlightFieldKey Function(FlightTraveler, TravelerField) keyOf;
  final VoidCallback onUseSavedPassport;

  @override
  Widget build(BuildContext context) {
    final labels = CheckoutLabels(AppLocalizations.of(context));
    final maxSeated = details.maxSeated;
    final isClassFull = details.seated.length >= maxSeated &&
        maxSeated < FlightDetailsViewModel.maxTravelers;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(labels.whosFlying,
            style: TextStyle(
                fontSize: 22,
                height: 1.15,
                color: context.uiInk,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(labels.passportPrompt,
            style: TextStyle(color: context.uiMuted, fontSize: 12)),
        const SizedBox(height: 14),
        CheckoutPanel(
          padding: const EdgeInsets.fromLTRB(13, 6, 13, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _counter(
                  FlightTravelerType.adult, labels.adults, labels.adultsHint),
              _counter(FlightTravelerType.child, labels.children,
                  labels.childrenHint),
              _counter(FlightTravelerType.infant, labels.infants,
                  labels.infantsHint),
              if (isClassFull) _Note(labels.notEnoughSeats(maxSeated)),
              if (details.count(FlightTravelerType.infant) > 0)
                _Note(labels.infantsNeedAdults),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final (index, traveler) in details.travelers.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: FlightTravelerCard(
              key: ValueKey(traveler),
              number: index + 1,
              traveler: traveler,
              enabled: !details.isSubmitting,
              keyOf: (field) => keyOf(traveler, field),
              problemOf: (field) => details.problemOf(traveler, field),
              onChanged: (changed) => details.update(traveler, changed),
              onToggle: () => details.toggle(traveler),
              onUseSavedPassport: index == 0 && details.hasSavedPassport
                  ? onUseSavedPassport
                  : null,
            ),
          ),
        CheckoutPanel(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_outline_rounded,
                  size: 15, color: context.uiMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  labels.passportPrivacy,
                  style: TextStyle(
                      color: context.uiMuted, fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _counter(FlightTravelerType type, String label, String hint) =>
      _CounterRow(
        label: label,
        hint: hint,
        value: details.count(type),
        onMinus: details.canRemove(type) ? () => details.remove(type) : null,
        onPlus: details.canAdd(type) ? () => details.add(type) : null,
      );
}

class _CounterRow extends StatelessWidget {
  final String label;
  final String hint;
  final int value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _CounterRow({
    required this.label,
    required this.hint,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, VoidCallback? onTap, String semantics) =>
        Semantics(
          button: true,
          enabled: onTap != null,
          label: semantics,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(9),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: onTap == null ? context.uiField : context.uiTint,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon,
                  size: 17,
                  color: onTap == null ? context.uiMuted : context.uiPrimary),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        color: context.uiInk,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
                Text(hint,
                    style: TextStyle(color: context.uiMuted, fontSize: 12)),
              ],
            ),
          ),
          button(Icons.remove_rounded, onMinus, '$label −'),
          SizedBox(
            width: 34,
            child: Text('$value',
                key: ValueKey('count-$label'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: context.uiInk,
                    fontWeight: FontWeight.w800,
                    fontSize: 14)),
          ),
          button(Icons.add_rounded, onPlus, '$label +'),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 6),
        child:
            Text(text, style: TextStyle(color: context.uiMuted, fontSize: 12)),
      );
}

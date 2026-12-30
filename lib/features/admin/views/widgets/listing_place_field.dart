import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/utils/highlight_match.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../../view_models/partner_listing_form_view_model.dart';
import 'listing_decoration.dart';

/// A city of a listing, or an airport of a flight, with suggestions.
class ListingPlaceField extends StatefulWidget {
  const ListingPlaceField({
    super.key,
    required this.form,
    required this.field,
    required this.label,
  });

  final PartnerListingFormViewModel form;
  final ListingField field;
  final String label;

  @override
  State<ListingPlaceField> createState() => _ListingPlaceFieldState();
}

class _ListingPlaceFieldState extends State<ListingPlaceField> {
  /// What was typed, marked in the suggestions.
  String _query = '';

  bool get _isAirport => widget.form.type == 'flight';

  FutureOr<Iterable<AirportOption>> _options(TextEditingValue written) {
    if (_isAirport) return widget.form.airports(written.text);
    return AirportOption.supported
        .where((airport) => airport.matches(written.text));
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    return ListingFieldFrame(
      type: form.type,
      label: widget.label,
      child: Autocomplete<AirportOption>(
        displayStringForOption: (airport) =>
            _isAirport ? airport.label : airport.city,
        initialValue: TextEditingValue(text: form.text(widget.field)),
        optionsBuilder: _options,
        onSelected: (airport) => form.choose(widget.field, airport),
        fieldViewBuilder: (context, controller, focusNode, onSubmitted) =>
            TextFormField(
          controller: controller,
          focusNode: focusNode,
          onChanged: (text) {
            _query = text;
            form.write(widget.field, text);
          },
          decoration: listingInputDecoration(context, form.type,
              labelText: _isAirport ? null : widget.label),
          validator: (_) => form.fieldProblem(widget.field) == null
              ? null
              : AppLocalizations.of(context).partnerRequiredField,
        ),
        optionsViewBuilder: (context, onSelected, options) => Align(
          alignment: AlignmentDirectional.topStart,
          child: Material(
            elevation: 4,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240, maxWidth: 420),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: options
                    .map((airport) => ListTile(
                          title: Text.rich(highlightMatch(
                              airport.label, _query, context.uiPrimary)),
                          subtitle: Text.rich(highlightMatch(
                              airport.airportName, _query, context.uiPrimary)),
                          onTap: () => onSelected(airport),
                        ))
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

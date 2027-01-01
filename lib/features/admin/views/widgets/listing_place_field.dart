import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/utils/highlight_match.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../../../models/flight_model.dart';
import '../../../../models/libyan_cities.dart';
import '../../view_models/partner_listing_form_view_model.dart';
import 'listing_decoration.dart';

/// A place that is offered: how it is written once chosen, and its two lines.
typedef _Place = ({
  String text,
  String name,
  String detail,
  VoidCallback choose,
});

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
  bool get _isCar => widget.form.type == 'car';

  String _cityName(String city) => AttractionModel.localizedCityName(
      city, Localizations.localeOf(context).languageCode);

  _Place _airport(AirportOption airport) => (
        text: _isAirport ? airport.label : airport.city,
        name: airport.label,
        detail: airport.airportName,
        choose: () => widget.form.choose(widget.field, airport),
      );

  _Place _city(LibyanCity city) => (
        text: _cityName(city.name),
        name: _cityName(city.name),
        detail: '',
        choose: () => widget.form.chooseCity(city),
      );

  FutureOr<Iterable<_Place>> _options(TextEditingValue written) {
    final form = widget.form;
    if (_isCar) return form.cities(written.text).map(_city);
    if (!_isAirport) {
      return AirportOption.supported
          .where((airport) => airport.matches(written.text))
          .map(_airport);
    }
    return form.airports(written.text).then((found) => found.map(_airport));
  }

  @override
  Widget build(BuildContext context) {
    final form = widget.form;
    return ListingFieldFrame(
      type: form.type,
      label: widget.label,
      child: Autocomplete<_Place>(
        displayStringForOption: (place) => place.text,
        initialValue: TextEditingValue(
            text: _isCar
                ? _cityName(form.text(widget.field))
                : form.text(widget.field)),
        optionsBuilder: _options,
        onSelected: (place) {
          place.choose();
          // Browsers open the list again while the field has the focus.
          FocusScope.of(context).unfocus();
        },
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
                    .map((place) => ListTile(
                          title: Text.rich(highlightMatch(
                              place.name, _query, context.uiPrimary)),
                          subtitle: place.detail.isEmpty
                              ? null
                              : Text.rich(highlightMatch(
                                  place.detail, _query, context.uiPrimary)),
                          onTap: () => onSelected(place),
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

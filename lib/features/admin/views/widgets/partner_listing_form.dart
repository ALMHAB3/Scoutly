import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../aircraft/aircraft_catalog.dart';
import '../../view_models/listing_attributes.dart';
import '../../view_models/partner_listing_form_view_model.dart';
import 'car_pickup_point_field.dart';
import 'listing_decoration.dart';
import 'listing_labels.dart';
import 'listing_photos.dart';
import 'listing_place_field.dart';
import 'listing_tags_field.dart';

/// Adds or edits a listing of a partner; pops with it once it is finished.
class PartnerListingForm extends StatefulWidget {
  const PartnerListingForm({super.key, required this.create});

  final PartnerListingFormViewModel Function() create;

  @override
  State<PartnerListingForm> createState() => _PartnerListingFormState();
}

class _PartnerListingFormState extends State<PartnerListingForm> {
  final _formKey = GlobalKey<FormState>();
  late final _form = widget.create();

  /// Of the fields the form can also change itself: a chosen city fills the
  /// country in.
  late final _controllers = {
    for (final field in ListingField.values)
      field: TextEditingController(text: _form.text(field)),
  };

  @override
  void initState() {
    super.initState();
    _form.addListener(_showTexts);
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _form.dispose();
    super.dispose();
  }

  void _showTexts() {
    for (final MapEntry(key: field, value: controller)
        in _controllers.entries) {
      final text = _form.text(field);
      if (controller.text != text) controller.text = text;
    }
  }

  Future<void> _save() async {
    // Shows what is wrong beside each field; the view model decides.
    _formKey.currentState!.validate();
    final listing = await _form.build();
    if (listing != null && mounted) Navigator.pop(context, listing);
  }

  Future<void> _pickTime(ListingField field) async {
    final now = DateTime.now();
    final current = _form.time(field) ?? now.add(const Duration(days: 14));
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
    );
    if (time == null || !mounted) return;
    _form.setTime(field,
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  String? _problemText(AppLocalizations l10n) => switch (_form.problem) {
        null => null,
        ListingProblem.price => l10n.partnerInvalidPrice,
        ListingProblem.country => l10n.partnerRequiredField,
        ListingProblem.hotelPhoto => l10n.partnerHotelPhotoRequired,
        ListingProblem.carPhoto => carText(l10n, 'photo_required'),
        ListingProblem.flightTimes => l10n.partnerInvalidFlightTimes,
        ListingProblem.pickupOutsideCity => carText(l10n, 'pin_outside_city'),
        ListingProblem.aircraftHasBookings =>
          l10n.partnerAircraftChangeHasBookings,
        ListingProblem.location => carText(l10n, 'location_failed'),
        ListingProblem.refused => _form.serverError ?? l10n.genericError,
      };

  // ---- Fields ----

  Widget _field(
    ListingField field,
    String label, {
    bool readOnly = false,
    int lines = 1,
    TextInputType? keyboard,
    String? helper,
    String? invalid,
    VoidCallback? onTap,
    Widget? icon,
  }) =>
      ListingFieldFrame(
        type: _form.type,
        label: label,
        child: TextFormField(
          controller: _controllers[field],
          maxLines: lines,
          keyboardType: keyboard,
          readOnly: readOnly,
          onTap: onTap,
          onChanged: (text) => _form.write(field, text),
          decoration: listingInputDecoration(
            context,
            _form.type,
            labelText: _form.type == 'flight' ? null : label,
            helperText: helper,
            suffixIcon: icon,
          ),
          validator: (_) => _error(_form.fieldProblem(field), invalid: invalid),
        ),
      );

  Widget _timeField(ListingField field, String label) => _field(
        field,
        label,
        readOnly: true,
        onTap: () => _pickTime(field),
        icon: const Icon(Icons.calendar_month_outlined),
      );

  String? _error(ListingFieldProblem? problem, {String? invalid}) {
    final l10n = AppLocalizations.of(context);
    return switch (problem) {
      null => null,
      ListingFieldProblem.missing => l10n.partnerRequiredField,
      ListingFieldProblem.invalid => invalid ?? l10n.partnerInvalidServiceField,
    };
  }

  Widget _place(ListingField field, String label) =>
      ListingPlaceField(form: _form, field: field, label: label);

  List<Widget> _fields(AppLocalizations l10n) {
    final type = _form.type;
    return [
      _field(ListingField.title,
          type == 'hotel' ? l10n.partnerHotelName : l10n.partnerListingTitle),
      ...switch (type) {
        'flight' => _flightFields(l10n),
        'hotel' => _hotelFields(l10n),
        'car' => [
            _place(ListingField.city, l10n.partnerCity),
            CarPickupPointField(form: _form),
            ListingTagsField(form: _form, title: l10n.carFeatures),
          ],
        'transfer' => [
            _place(ListingField.pickupCity, l10n.transferPickupLabel),
            _place(ListingField.dropoffCity, l10n.transferDropoffLabel),
            _timeField(ListingField.pickupTime, l10n.transferDate),
          ],
        _ => [_place(ListingField.city, l10n.partnerCity)],
      },
      _field(ListingField.country, l10n.partnerCountry,
          readOnly: type != 'hotel'),
      if (type != 'flight')
        _field(ListingField.description, l10n.partnerDescription, lines: 3),
      ...switch (type) {
        'flight' => const [],
        'hotel' => [HotelPhotosField(form: _form)],
        'car' => [CarPhotoField(form: _form)],
        _ => [
            _field(ListingField.imageUrl, l10n.partnerImageUrl,
                keyboard: TextInputType.url),
          ],
      },
      _field(
        ListingField.price,
        switch (type) {
          'flight' => l10n.partnerTicketPrice,
          'hotel' => l10n.hotelNightPrice,
          _ => l10n.partnerPrice,
        },
        keyboard: const TextInputType.numberWithOptions(decimal: true),
      ),
    ];
  }

  List<Widget> _flightFields(AppLocalizations l10n) => [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(l10n.partnerFlightRoute,
                style: Theme.of(context).textTheme.titleSmall),
          ),
        ),
        _place(ListingField.origin, l10n.partnerOriginCity),
        _place(ListingField.destination, l10n.partnerDestinationCity),
        _timeField(ListingField.departure, l10n.partnerDepartureTime),
        _timeField(ListingField.arrival, l10n.partnerArrivalTime),
        _aircraftSelector(l10n),
      ];

  List<Widget> _hotelFields(AppLocalizations l10n) {
    final rating = _form.existing?.googleRating ?? 0;
    return [
      _place(ListingField.city, l10n.partnerCity),
      _field(ListingField.locationName, l10n.partnerHotelLocationName),
      _field(
        ListingField.location,
        l10n.partnerHotelGoogleMapsUrl,
        helper: l10n.partnerHotelLocationHint,
        invalid: l10n.partnerHotelLocationInvalid,
      ),
      ListingFieldFrame(
        type: _form.type,
        label: l10n.partnerHotelGoogleRating,
        child: TextFormField(
          initialValue: rating > 0 ? rating.toStringAsFixed(1) : '',
          readOnly: true,
          decoration: listingInputDecoration(
            context,
            _form.type,
            labelText: l10n.partnerHotelGoogleRating,
            helperText: rating > 0
                ? l10n.partnerHotelGoogleRatingReadOnly
                : l10n.partnerHotelGoogleRatingPending,
          ),
        ),
      ),
      ListingTagsField(form: _form, title: l10n.partnerAmenities),
    ];
  }

  Widget _aircraftSelector(AppLocalizations l10n) {
    final aircraft = _form.aircraft;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            initialValue: aircraft.id,
            decoration: InputDecoration(labelText: l10n.partnerAircraft),
            items: [
              for (final option in libyanFleetAircraft)
                DropdownMenuItem(
                  value: option.id,
                  child: Text(option.name),
                ),
            ],
            onChanged: _form.isSaving ? null : (id) => _form.aircraftId = id!,
          ),
          const SizedBox(height: 4),
          Text(
            l10n.partnerAircraftCapacity(
              aircraft.seatCapacity,
              aircraft.rowCount,
              aircraft.seatLayout,
            ),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: context.uiMuted,
                ),
          ),
        ],
      ),
    );
  }

  Widget _attributeField(String key, AppLocalizations l10n) {
    final label = attributeLabel(l10n, key);
    final kind = attributeKind(_form.type, key);
    return switch (kind) {
      AttributeKind.yesNo => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(label),
          value: _form.isOn(key),
          onChanged: (on) => _form.turn(key, on),
        ),
      AttributeKind.choice => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: DropdownButtonFormField<String>(
            initialValue: _form.attribute(key),
            decoration:
                listingInputDecoration(context, _form.type, labelText: label),
            items: [
              for (final choice in attributeChoices[key]!)
                DropdownMenuItem(
                  value: choice,
                  child: Text(choiceLabel(l10n, key, choice)),
                ),
            ],
            onChanged: _form.isSaving
                ? null
                : (choice) => _form.writeAttribute(key, choice!),
          ),
        ),
      _ => ListingFieldFrame(
          type: _form.type,
          label: label,
          child: TextFormField(
            initialValue: _form.attribute(key),
            maxLines: kind == AttributeKind.list ? 2 : 1,
            keyboardType: kind == AttributeKind.number
                ? const TextInputType.numberWithOptions(decimal: true)
                : null,
            onChanged: (text) => _form.writeAttribute(key, text),
            decoration: listingInputDecoration(
              context,
              _form.type,
              labelText: _form.type == 'flight' ? null : label,
              helperText: kind == AttributeKind.list
                  ? l10n.partnerCommaSeparatedHint
                  : null,
            ),
            validator: (_) => _error(_form.problemOf(key)),
          ),
        ),
    };
  }

  // ---- The dialog ----

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _form,
        builder: (context, _) => _dialog(context),
      );

  Widget _dialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final screenSize = MediaQuery.sizeOf(context);
    final dialogWidth = math.min(520.0, screenSize.width - 32);
    final dialogHeight = math.min(720.0, screenSize.height * 0.78);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  _form.isNew
                      ? l10n.partnerCreateListing
                      : l10n.partnerEditListing,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ..._fields(l10n),
                      for (final key in listingAttributes(_form.type))
                        _attributeField(key, l10n),
                      if (_problemText(l10n) case final problem?) ...[
                        const SizedBox(height: 10),
                        Text(problem,
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.error)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    onPressed:
                        _form.isSaving ? null : () => Navigator.pop(context),
                    child: Text(l10n.partnerCancel),
                    variant: AppButtonVariant.text,
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    onPressed: _form.isSaving ? null : _save,
                    child: _form.isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: ScoutlyLoadingIndicator(),
                          )
                        : Text(l10n.partnerSave),
                    expand: false,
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

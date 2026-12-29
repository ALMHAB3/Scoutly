import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../../view_models/catalog_editor_view_models.dart';
import 'form_mistakes.dart';
import 'offer_stops_editor.dart';

/// Fills an offer or a monument; pops with it when it is complete.
class CatalogEditor<T> extends StatefulWidget {
  const CatalogEditor({super.key, required this.create});

  final CatalogEditorViewModel<T> Function() create;

  @override
  State<CatalogEditor<T>> createState() => _CatalogEditorState<T>();
}

class _CatalogEditorState<T> extends State<CatalogEditor<T>> {
  late final _entry = widget.create();
  final _formKey = GlobalKey<FormState>();
  final _tagInput = TextEditingController();
  final _tagInputAr = TextEditingController();
  late final _controllers = {
    for (final field in CatalogField.values)
      field: TextEditingController(text: _entry.text(field)),
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _tagInput.dispose();
    _tagInputAr.dispose();
    _entry.dispose();
    super.dispose();
  }

  void _save() {
    if (!showMistakes(_formKey)) return;
    if (_entry.build() case final entry?) Navigator.pop(context, entry);
  }

  Widget _field(
    CatalogField field,
    String label, {
    int lines = 1,
    String? helper,
  }) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: _controllers[field],
        maxLines: lines,
        onChanged: (text) => _entry.write(field, text),
        keyboardType: field.isNumber
            ? const TextInputType.numberWithOptions(decimal: true)
            : null,
        validator: (_) => switch (_entry.problem(field)) {
          null => null,
          CatalogProblem.missing => l10n.partnerRequiredField,
          CatalogProblem.invalid => l10n.partnerInvalidServiceField,
          CatalogProblem.notAboveTotal => l10n.adminOriginalPriceInvalid,
        },
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 3,
          errorMaxLines: 3,
          filled: true,
          fillColor: isDark ? AppColors.darkSurfaceSecondary : context.uiField,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
                color: isDark ? AppColors.darkBorder : context.uiBorder),
          ),
        ),
      ),
    );
  }

  Widget _flightPicker(AppLocalizations l10n, OfferEditorViewModel offer) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<FlightModel>(
        initialValue: offer.flight,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: l10n.adminLinkedFlight,
          helperText: l10n.adminFlightOptional,
          helperMaxLines: 3,
          filled: true,
          fillColor: isDark ? AppColors.darkSurfaceSecondary : context.uiField,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
                color: isDark ? AppColors.darkBorder : context.uiBorder),
          ),
        ),
        items: [
          DropdownMenuItem(child: Text(l10n.offerWithoutFlight)),
          ...offer.flights.map((flight) => DropdownMenuItem(
                value: flight,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${flight.airline} · ${flight.flightNumber} · '
                        '${flight.originCode} → ${flight.destinationCode}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    CurrencyAmountText(
                      amount: flight.economyPrice,
                      sourceCurrencyCode: flight.priceCurrencyCode,
                      decimalDigits: 0,
                    ),
                  ],
                ),
              )),
        ],
        onChanged:
            offer.flights.isEmpty ? null : (flight) => offer.flight = flight,
      ),
    );
  }

  Widget _tags({
    required String title,
    required TextEditingController input,
    required String hint,
    required List<String> tags,
    required ValueChanged<String> onAdd,
    required ValueChanged<String> onRemove,
    TextDirection? direction,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    void add(String written) {
      onAdd(written);
      input.clear();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: input,
                textDirection: direction,
                textInputAction: TextInputAction.done,
                onSubmitted: add,
                decoration: InputDecoration(
                  hintText: hint,
                  filled: true,
                  fillColor:
                      isDark ? AppColors.darkSurfaceSecondary : context.uiField,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            IconButton(
              tooltip: AppLocalizations.of(context).add,
              onPressed: () => add(input.text),
              icon: const Icon(Icons.add_circle_outline_rounded),
              color: AppColors.primary,
            ),
          ],
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in tags)
                InputChip(label: Text(tag), onDeleted: () => onRemove(tag)),
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> _offerFields(
          AppLocalizations l10n, OfferEditorViewModel offer) =>
      [
        _field(CatalogField.title, l10n.adminTitle),
        _field(CatalogField.titleAr, l10n.adminOfferTitleArabic),
        _field(CatalogField.location, l10n.adminLocation),
        _field(CatalogField.locationAr, l10n.adminOfferCityArabic),
        _field(CatalogField.country, l10n.adminCountry),
        _field(CatalogField.countryAr, l10n.adminOfferCountryArabic),
        _field(CatalogField.destinationCode, l10n.adminDestinationCode),
        _field(CatalogField.description, l10n.adminDescription, lines: 4),
        _field(CatalogField.descriptionAr, l10n.adminOfferDescriptionArabic,
            lines: 4),
        _field(CatalogField.imageUrl, l10n.adminImageUrl),
        _field(CatalogField.badge, l10n.adminBadge),
        _field(CatalogField.hotelPricePerNight, l10n.adminHotelPriceNight),
        _field(CatalogField.durationNights, l10n.adminNights),
        _field(CatalogField.rating, l10n.adminRating),
        _field(CatalogField.reviewCount, l10n.adminReviewCount),
        _flightPicker(l10n, offer),
        _field(CatalogField.category, l10n.adminCategory),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.adminFeaturedBadge),
          value: offer.isFeatured,
          onChanged: (value) => offer.isFeatured = value,
        ),
        SwitchListTile(
          key: const ValueKey('offer-on-board'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.adminOfferShowOnBoard),
          subtitle: Text(l10n.adminOfferShowOnBoardHint),
          value: offer.isAnnounced,
          onChanged: (value) => offer.isAnnounced = value,
        ),
        if (offer.showsTotal)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CurrencyAmountText(
              amount: offer.total,
              prefix: '${l10n.adminCalculatedOfferTotal}: ',
              decimalDigits: 0,
              style: TextStyle(
                  color: context.uiPrimary, fontWeight: FontWeight.w800),
            ),
          ),
        _field(CatalogField.originalPrice, l10n.adminOriginalPrice,
            helper: l10n.adminOriginalPriceHint),
        _tags(
          title: l10n.adminHighlights,
          input: _tagInput,
          hint: l10n.partnerAmenityInputHint,
          tags: offer.tags,
          onAdd: offer.addTags,
          onRemove: offer.removeTag,
        ),
        const SizedBox(height: 12),
        _tags(
          title: l10n.adminOfferHighlightsArabic,
          input: _tagInputAr,
          hint: l10n.adminOfferHighlightsArabicHint,
          tags: offer.tagsAr,
          onAdd: offer.addArabicTags,
          onRemove: offer.removeArabicTag,
          direction: TextDirection.rtl,
        ),
        const SizedBox(height: 18),
        OfferStopsEditor(
          stops: offer.stops,
          maxDay: offer.lastDay,
          city: offer.text(CatalogField.location).trim(),
          onChanged: (stops) => offer.stops = stops,
        ),
      ];

  List<Widget> _monumentFields(AppLocalizations l10n) => [
        _field(CatalogField.title, l10n.adminTitle),
        _field(CatalogField.location, l10n.adminLocation),
        _field(CatalogField.categoryTag, l10n.adminCategoryTag),
        _field(CatalogField.description, l10n.adminDescription, lines: 4),
        _field(CatalogField.workingHours, l10n.adminWorkingHours),
        _field(CatalogField.bestTimeToVisit, l10n.adminBestTime),
        _field(CatalogField.entryFee, l10n.adminEntryFee),
        _field(CatalogField.imageUrl, l10n.adminImageUrl),
        _field(CatalogField.rating, l10n.adminRating),
        _field(CatalogField.reviewCount, l10n.adminReviewCount),
        _field(CatalogField.category, l10n.adminCategory),
        _tags(
          title: l10n.adminTagsLandmarks,
          input: _tagInput,
          hint: l10n.partnerAmenityInputHint,
          tags: _entry.tags,
          onAdd: _entry.addTags,
          onRemove: _entry.removeTag,
        ),
      ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _entry,
        builder: (context, _) => _dialog(context),
      );

  Widget _dialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entry = _entry;
    final (title, fields) = switch (entry) {
      OfferEditorViewModel offer => (
          offer.isNew ? l10n.adminAddOffer : l10n.adminEditOffer,
          _offerFields(l10n, offer)
        ),
      _ => (
          entry.isNew ? l10n.adminAddMonument : l10n.adminEditMonument,
          _monumentFields(l10n)
        ),
    };
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 560,
        height: MediaQuery.sizeOf(context).height * .88,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(title,
                        style: Theme.of(context).textTheme.titleLarge),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: fields,
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  AppButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n.partnerCancel),
                    variant: AppButtonVariant.text,
                  ),
                  const SizedBox(width: 8),
                  AppButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(l10n.partnerSave),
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

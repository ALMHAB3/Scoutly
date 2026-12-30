import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/services/current_location_service.dart';
import '../../../../core/services/location_settings_service.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/hotel_destination_suggestion.dart';
import '../../../nearby/views/widgets/nearby_errors.dart';
import '../../view_models/hotel_search_view_model.dart';
import '../hotel_labels.dart';

/// Where the hotel should be: the typed place, or where the customer is.
class HotelDestinationField extends StatelessWidget {
  const HotelDestinationField({
    super.key,
    required this.viewModel,
    required this.city,
    required this.focus,
    required this.onUseLocation,
  });

  final HotelSearchViewModel viewModel;
  final TextEditingController city;
  final FocusNode focus;
  final VoidCallback onUseLocation;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = HotelLabels(l10n);
    final language = Localizations.localeOf(context).languageCode;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(
        children: [
          Icon(Icons.location_on_outlined, size: 20, color: context.uiPrimary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  labels.destination,
                  style: TextStyle(fontSize: 12, color: context.uiMuted),
                ),
                TextField(
                  controller: city,
                  focusNode: focus,
                  textInputAction: TextInputAction.search,
                  onChanged: (text) => viewModel.type(text, language: language),
                  onSubmitted: (_) => viewModel.suggest(language: language),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.uiInk,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: l10n.hotelDestinationHint,
                    filled: false,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ],
            ),
          ),
          viewModel.isLocating
              ? const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: ScoutlyLoadingIndicator(),
                  ),
                )
              : IconButton(
                  tooltip: l10n.useCurrentLocation,
                  onPressed: onUseLocation,
                  icon: Icon(Icons.my_location_rounded,
                      color: context.uiPrimary, size: 20),
                ),
        ],
      ),
    ).animate().fade(duration: 300.ms);
  }
}

/// The places offered for the typed text.
class HotelDestinationList extends StatelessWidget {
  const HotelDestinationList(
      {super.key, required this.viewModel, required this.onChoose});

  final HotelSearchViewModel viewModel;
  final ValueChanged<HotelDestinationSuggestion> onChoose;

  TextSpan _highlighted(BuildContext context, String value) {
    final query = viewModel.text.trim();
    final start = value.toLowerCase().indexOf(query.toLowerCase());
    if (query.isEmpty || start < 0) return TextSpan(text: value);
    final end = start + query.length;
    return TextSpan(children: [
      TextSpan(text: value.substring(0, start)),
      TextSpan(
        text: value.substring(start, end),
        style: TextStyle(
          color: context.uiPrimary,
          fontWeight: FontWeight.w800,
        ),
      ),
      TextSpan(text: value.substring(end)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (viewModel.text.trim().length < 2 || viewModel.destination != null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final places = viewModel.destinations;
    Widget content;
    if (places.isLoading) {
      content = ListTile(
        dense: true,
        leading: const SizedBox(
          width: 20,
          height: 20,
          child: ScoutlyLoadingIndicator(),
        ),
        title: Text(l10n.hotelLoadingDestinations),
      );
    } else if (places.hasFailed) {
      content = ListTile(
        dense: true,
        leading: const Icon(Icons.error_outline_rounded),
        title: Text(l10n.hotelDestinationSuggestionsError),
      );
    } else if (places.suggestions.isEmpty) {
      content = ListTile(
        dense: true,
        leading: const Icon(Icons.search_off_rounded),
        title: Text(l10n.hotelNoDestinationSuggestions),
      );
    } else {
      content = ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 240),
        child: ListView(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          children: places.suggestions.map((suggestion) {
            final displayName = suggestion.displayName(language);
            final country = suggestion.displayCountry(language);
            return ListTile(
              dense: true,
              leading: const Icon(Icons.place_outlined),
              title: Text.rich(_highlighted(context, displayName)),
              subtitle: country.isEmpty ? null : Text(country),
              onTap: () => onChoose(suggestion),
            );
          }).toList(growable: false),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        elevation: 5,
        color: context.uiSurface,
        borderRadius: BorderRadius.circular(14),
        child: content,
      ),
    );
  }
}

/// Why nothing was searched.
class HotelSearchProblems extends StatelessWidget {
  const HotelSearchProblems({super.key, required this.viewModel});

  final HotelSearchViewModel viewModel;

  Future<void> _openSettings(CurrentLocationError error) async {
    if (!LocationSettingsService.isSupported) return;
    if (error == CurrentLocationError.serviceDisabled) {
      await LocationSettingsService.openLocationSettings();
    } else {
      await LocationSettingsService.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (viewModel.needsDestination)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
            child: Text(
              l10n.hotelSelectDestination,
              style: TextStyle(color: context.uiDanger, fontSize: 12),
            ),
          ),
        if (viewModel.locationError case final error?)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    locationErrorText(l10n, error),
                    style: TextStyle(color: context.uiDanger, fontSize: 12),
                  ),
                ),
                AppButton.icon(
                  onPressed: () => _openSettings(error),
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: Text(l10n.openLocationSettings),
                  variant: AppButtonVariant.text,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

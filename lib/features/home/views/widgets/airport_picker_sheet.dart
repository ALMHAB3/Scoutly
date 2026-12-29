import 'package:flutter/material.dart';

import '../../../../core/utils/city_names.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../../view_models/airport_picker_view_model.dart';

/// Lets the customer look for an airport, starting with the [known] ones.
Future<AirportOption?> showAirportPicker(
        BuildContext context, List<AirportOption> known) =>
    showModalBottomSheet<AirportOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) =>
          AirportPickerSheet(create: () => AirportPickerViewModel(known)),
    );

class AirportPickerSheet extends StatefulWidget {
  const AirportPickerSheet({super.key, required this.create});

  final AirportPickerViewModel Function() create;

  @override
  State<AirportPickerSheet> createState() => _AirportPickerSheetState();
}

class _AirportPickerSheetState extends State<AirportPickerSheet> {
  late final _viewModel = widget.create();

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _submit(String query) async {
    final airport = await _viewModel.submit(query);
    if (airport != null && mounted) Navigator.pop(context, airport);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _sheet(context),
      );

  Widget _sheet(BuildContext context) {
    final results = _viewModel.results;
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.72,
        child: Column(
          children: [
            Text(
              l10n.selectAirportTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              autofocus: true,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: l10n.selectAirportTitle,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: _viewModel.type,
              onSubmitted: _submit,
            ),
            const SizedBox(height: 8),
            if (_viewModel.isLoading)
              const SizedBox(
                height: 42,
                child: Center(
                  child: ScoutlyLoadingIndicator(width: 84, height: 38),
                ),
              ),
            Expanded(
              child: results.isEmpty
                  ? Center(
                      child: Text(
                        l10n.noResults,
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final airport = results[index];
                        final isArabic =
                            Localizations.localeOf(context).languageCode ==
                                'ar';
                        final cityName = (isArabic
                                ? airportCityName(airport.code, l10n)
                                : null) ??
                            airport.city;
                        final countryName = isArabic
                            ? _countryName(airport, l10n)
                            : airport.country;
                        final airportDetails = <String>[
                          airport.airportName,
                          if (airport.icaoCode.isNotEmpty) airport.icaoCode,
                          countryName,
                          airport.isMajor
                              ? l10n.airportMajorLabel
                              : l10n.airportMinorLabel,
                        ].where((part) => part.isNotEmpty).join(' · ');
                        return ListTile(
                          leading: CircleAvatar(
                            child: Icon(
                              airport.isMajor
                                  ? Icons.flight_takeoff_rounded
                                  : Icons.flight_rounded,
                            ),
                          ),
                          title: Text(
                            '$cityName · $countryName [${airport.code}]',
                          ),
                          subtitle: Text(airportDetails),
                          onTap: () => Navigator.pop(context, airport),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

String _countryName(AirportOption airport, AppLocalizations l10n) =>
    switch (airport.country.toLowerCase()) {
      'libya' => l10n.countryLibya,
      'egypt' => l10n.countryEgypt,
      'saudi arabia' => l10n.countrySaudiArabia,
      'turkey' || 'turkiye' => l10n.countryTurkey,
      'indonesia' => l10n.countryIndonesia,
      'united arab emirates' || 'uae' => l10n.countryUnitedArabEmirates,
      'maldives' => l10n.countryMaldives,
      'tunisia' => l10n.countryTunisia,
      _ => airport.country,
    };

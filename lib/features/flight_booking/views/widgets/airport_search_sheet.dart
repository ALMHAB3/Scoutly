import 'package:flutter/material.dart';

import '../../../../core/utils/highlight_match.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/flight_model.dart';
import '../../view_models/airport_search_view_model.dart';
import '../flight_labels.dart';

/// Lets the customer look for an airport.
Future<AirportOption?> showAirportSearch(BuildContext context) =>
    showModalBottomSheet<AirportOption>(
      context: context,
      showDragHandle: true,
      builder: (_) => const AirportSearchSheet(),
    );

class AirportSearchSheet extends StatefulWidget {
  const AirportSearchSheet(
      {super.key, this.create = AirportSearchViewModel.new});

  final AirportSearchViewModel Function() create;

  @override
  State<AirportSearchSheet> createState() => _AirportSearchSheetState();
}

class _AirportSearchSheetState extends State<AirportSearchSheet> {
  late final _viewModel = widget.create()..load();

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                l10n.selectAirportTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: l10n.partnerAirportSearch,
                border: const OutlineInputBorder(),
              ),
              onChanged: _viewModel.type,
            ),
          ),
          Flexible(
            child: ListenableBuilder(listenable: _viewModel, builder: _results),
          ),
        ],
      ),
    );
  }

  Widget _results(BuildContext context, Widget? _) {
    final airports = _viewModel.airports;
    if (airports.isEmpty) {
      return Center(
        child: _viewModel.isLoading
            ? const ScoutlyLoadingIndicator()
            : Text(AppLocalizations.of(context).noResults),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: airports.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) =>
          _AirportTile(airports[index], query: _viewModel.query),
    );
  }
}

class _AirportTile extends StatelessWidget {
  const _AirportTile(this.airport, {required this.query});

  final AirportOption airport;
  final String query;

  @override
  Widget build(BuildContext context) {
    final city = airportCity(airport.code, AppLocalizations.of(context));
    TextSpan highlighted(String text) =>
        highlightMatch(text, query, context.uiPrimary);
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: context.uiTint,
        child: Text(
          airport.code,
          style: TextStyle(
            color: context.uiPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      title: Text.rich(highlighted('$city [${airport.code}]')),
      subtitle:
          Text.rich(highlighted('${airport.airportName} · ${airport.country}')),
      onTap: () => Navigator.pop(context, airport),
    );
  }
}

import 'package:flutter/material.dart';

import '../../data/visa_countries.dart';

/// Opens a searchable country picker and returns the chosen ISO code.
/// The list narrows as the applicant types, matching the Arabic name, the
/// English name or the ISO code, so both scripts filter the same list.
Future<String?> showVisaCountryPicker(
  BuildContext context, {
  String? selectedIso,
  required String title,
  required String searchHint,
  required String noResultsLabel,
  List<VisaCountry> countries = visaCountries,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _VisaCountryPickerSheet(
      selectedIso: selectedIso,
      title: title,
      searchHint: searchHint,
      noResultsLabel: noResultsLabel,
      countries: countries,
    ),
  );
}

class _VisaCountryPickerSheet extends StatefulWidget {
  const _VisaCountryPickerSheet({
    required this.selectedIso,
    required this.title,
    required this.searchHint,
    required this.noResultsLabel,
    required this.countries,
  });

  final String? selectedIso;
  final String title;
  final String searchHint;
  final String noResultsLabel;
  final List<VisaCountry> countries;

  @override
  State<_VisaCountryPickerSheet> createState() =>
      _VisaCountryPickerSheetState();
}

class _VisaCountryPickerSheetState extends State<_VisaCountryPickerSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<VisaCountry> get _results {
    final raw = _query.trim();
    if (raw.isEmpty) return widget.countries;
    final lower = raw.toLowerCase();
    return widget.countries
        .where((c) =>
            c.ar.contains(raw) ||
            c.en.toLowerCase().contains(lower) ||
            c.iso.toLowerCase().contains(lower))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              widget.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              key: const ValueKey('visa-nationality-search'),
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: widget.searchHint,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: results.isEmpty
                ? Center(child: Text(widget.noResultsLabel))
                : ListView.builder(
                    itemCount: results.length,
                    itemBuilder: (ctx, index) {
                      final c = results[index];
                      final selected = c.iso == widget.selectedIso;
                      return ListTile(
                        key: ValueKey('visa-country-${c.iso}'),
                        title: Text('${c.ar} (${c.en})'),
                        trailing:
                            selected ? const Icon(Icons.check) : null,
                        onTap: () => Navigator.of(context).pop(c.iso),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

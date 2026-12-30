import 'package:flutter/material.dart';

import '../core/constants/visa_countries.dart';

/// Opens a searchable country picker and returns the chosen ISO code.
/// The list narrows as the applicant types, matching the Arabic name, the
/// English name or the ISO code, so both scripts filter the same list.
Future<String?> showCountryPicker(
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
    builder: (ctx) => _CountryPickerSheet(
      selectedIso: selectedIso,
      title: title,
      searchHint: searchHint,
      noResultsLabel: noResultsLabel,
      countries: countries,
    ),
  );
}

class _CountryPickerSheet extends StatefulWidget {
  const _CountryPickerSheet({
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
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<VisaCountry> get _results {
    final typed = _plain(_query.trim());
    if (typed.isEmpty) return widget.countries;
    return widget.countries
        .where((c) =>
            [c.ar, c.en, c.iso].any((name) => _plain(name).contains(typed)))
        .toList();
  }

  /// Letters that are often typed for one another are the same.
  static String _plain(String text) => text
      .toLowerCase()
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي');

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
              key: const ValueKey('country-search'),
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
                        key: ValueKey('country-${c.iso}'),
                        title: Text('${c.ar} (${c.en})'),
                        trailing: selected ? const Icon(Icons.check) : null,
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

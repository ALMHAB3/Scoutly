import 'dart:async';

import 'package:flutter/material.dart';

import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/app_routes.dart';
import '../view_models/attractions_view_model.dart';
import 'attraction_category.dart';
import 'widgets/attraction_results.dart';
import 'widgets/attraction_search_field.dart';

/// Landmarks by city, name and category.
class AttractionsScreen extends StatefulWidget {
  const AttractionsScreen({super.key, this.create = AttractionsViewModel.new});

  final AttractionsViewModel Function() create;

  @override
  State<AttractionsScreen> createState() => _AttractionsScreenState();
}

class _AttractionsScreenState extends State<AttractionsScreen> {
  late final _viewModel = widget.create();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  bool _opened = false;

  String get _language => Localizations.localeOf(context).languageCode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_opened) return;
    _opened = true;
    unawaited(_open());
  }

  Future<void> _open() async {
    final place = await _viewModel.open(language: _language);
    if (mounted && place != null) _write(place);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _write(String text) => _search.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );

  void _hideKeyboard() {
    if (mounted) FocusScope.of(context).unfocus();
  }

  void _submit() {
    if (_search.text.trim().isEmpty) return;
    _hideKeyboard();
    unawaited(_viewModel.submit(_search.text, language: _language));
  }

  void _searchCity(String name) {
    _write(name);
    _hideKeyboard();
    unawaited(_viewModel.searchCity(name, language: _language));
  }

  void _clear() {
    _search.clear();
    _viewModel.clear();
    _searchFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.attractionsTitle),
        actions: [
          IconButton(
            key: const ValueKey('attractions-plan'),
            onPressed: () => Navigator.pushNamed(context, AppRoutes.planTrip),
            icon: const Icon(Icons.edit_calendar_rounded),
            tooltip: l10n.planTripTitle,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(children: [
              AttractionSearchField(
                controller: _search,
                focusNode: _searchFocus,
                suggestionsFor: (text) =>
                    _viewModel.suggestions(text, language: _language),
                onChanged: (text) => _viewModel.type(text,
                    language: _language, onSearch: _hideKeyboard),
                onChosen: (place) =>
                    unawaited(_viewModel.choose(place, language: _language)),
                onSubmitted: _submit,
                onCleared: _clear,
              ),
              const SizedBox(height: 4),
              ListenableBuilder(
                listenable: _viewModel,
                builder: (_, __) => _categories(l10n),
              ),
            ]),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _viewModel,
              builder: (_, __) =>
                  AttractionResults(viewModel: _viewModel, onCity: _searchCity),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categories(AppLocalizations l10n) => SizedBox(
        height: 48,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: AttractionsViewModel.categories.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final category = AttractionsViewModel.categories[i];
            // The tap area is taller than the chip that is drawn.
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: () => _viewModel.setCategory(category),
              child: Center(
                child: AppChip(
                  label: attractionCategoryLabel(l10n, category),
                  selected: _viewModel.selectedCategory == category,
                  onTap: () => _viewModel.setCategory(category),
                ),
              ),
            );
          },
        ),
      );
}

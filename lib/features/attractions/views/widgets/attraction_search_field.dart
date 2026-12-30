import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_place_suggestion.dart';

/// The search field of the landmarks page with its suggestions.
class AttractionSearchField extends StatelessWidget {
  const AttractionSearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.suggestionsFor,
    required this.onChanged,
    required this.onChosen,
    required this.onSubmitted,
    required this.onCleared,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Future<List<AttractionPlaceSuggestion>> Function(String text)
      suggestionsFor;
  final ValueChanged<String> onChanged;
  final ValueChanged<AttractionPlaceSuggestion> onChosen;
  final VoidCallback onSubmitted;
  final VoidCallback onCleared;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    return Container(
      height: 48,
      decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurfaceSecondary : context.uiField,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: isDark ? AppColors.darkTextSecondary : context.uiMuted)),
      child: Autocomplete<AttractionPlaceSuggestion>(
        textEditingController: controller,
        focusNode: focusNode,
        displayStringForOption: (suggestion) => suggestion.label,
        optionsBuilder: (value) => suggestionsFor(value.text),
        onSelected: onChosen,
        optionsViewBuilder: (_, onSelected, options) =>
            _Suggestions(options: options, onSelected: onSelected),
        fieldViewBuilder: (_, controller, focusNode, __) => ListenableBuilder(
          listenable: controller,
          builder: (_, __) => _field(context, l10n),
        ),
      ),
    );
  }

  Widget _field(BuildContext context, AppLocalizations l10n) => TextField(
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        onSubmitted: (_) => onSubmitted(),
        decoration: InputDecoration(
          hintText: l10n.attractionSearchHint,
          prefixIcon: IconButton(
            tooltip: l10n.homeSearchButton,
            onPressed: onSubmitted,
            icon: const Icon(Icons.search_rounded,
                color: AppColors.textSecondary, size: 20),
          ),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: l10n.clearSearch,
                  onPressed: onCleared,
                  icon: Icon(Icons.close_rounded,
                      color: context.uiMuted, size: 19),
                ),
          border: InputBorder.none,
          filled: false,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      );
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.options, required this.onSelected});

  final Iterable<AttractionPlaceSuggestion> options;
  final ValueChanged<AttractionPlaceSuggestion> onSelected;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Material(
        elevation: 5,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: ListView(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            children: [
              for (final suggestion in options)
                _tile(
                    suggestion,
                    [suggestion.city, suggestion.country]
                        .where((part) => part.isNotEmpty)
                        .join(', ')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(AttractionPlaceSuggestion suggestion, String location) =>
      ListTile(
        dense: true,
        leading: const Icon(Icons.place_outlined),
        title: Text(suggestion.label),
        subtitle: location.isEmpty ? null : Text(location),
        onTap: () => onSelected(suggestion),
      );
}

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// A titled box for one travel preference.
class PreferenceSection extends StatelessWidget {
  final String title;
  final Widget child;

  const PreferenceSection({
    super.key,
    required this.title,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          AppCard(
            padding: const EdgeInsets.all(14),
            radius: 12,
            shadow: false,
            child: child,
          ),
        ],
      );
}

/// Chips of which one is chosen.
class PreferenceChoice<T> extends StatelessWidget {
  final Map<T, String> options;
  final T? value;
  final ValueChanged<T> onChanged;

  const PreferenceChoice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        children: [
          for (final option in options.entries)
            ChoiceChip(
              label: Text(option.value),
              selected: option.key == value,
              backgroundColor: _chipColor(context),
              selectedColor: AppColors.primary,
              checkmarkColor: AppColors.white,
              labelStyle: _chipText(context, option.key == value),
              onSelected: (_) => onChanged(option.key),
            ),
        ],
      );
}

class BudgetChoice extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const BudgetChoice({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PreferenceChoice(
      options: {
        'budget': l10n.travelBudgetLow,
        'balanced': l10n.travelBudgetBalanced,
        'luxury': l10n.travelBudgetLuxury,
      },
      value: value,
      onChanged: onChanged,
    );
  }
}

class PaceChoice extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const PaceChoice({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PreferenceChoice(
      options: {
        'relaxed': l10n.travelPaceRelaxed,
        'balanced': l10n.travelPaceBalanced,
        'packed': l10n.travelPacePacked,
      },
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Chips of which any number is chosen.
class InterestsChoice extends StatelessWidget {
  final List<String> selected;
  final ValueChanged<List<String>> onChanged;

  const InterestsChoice({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final options = {
      'culture': l10n.travelInterestCulture,
      'food': l10n.travelInterestFood,
      'nature': l10n.travelInterestNature,
      'beaches': l10n.travelInterestBeaches,
      'history': l10n.travelInterestHistory,
      'shopping': l10n.travelInterestShopping,
      'adventure': l10n.travelInterestAdventure,
    };
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final option in options.entries)
          FilterChip(
            label: Text(option.value),
            selected: selected.contains(option.key),
            backgroundColor: _chipColor(context),
            selectedColor: AppColors.primary,
            checkmarkColor: AppColors.white,
            labelStyle: _chipText(context, selected.contains(option.key)),
            onSelected: (add) => onChanged([
              for (final interest in selected)
                if (interest != option.key) interest,
              if (add) option.key,
            ]),
          ),
      ],
    );
  }
}

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

Color _chipColor(BuildContext context) =>
    _isDark(context) ? AppColors.darkSurfaceSecondary : context.uiField;

TextStyle _chipText(BuildContext context, bool selected) => TextStyle(
      color: selected
          ? AppColors.white
          : _isDark(context)
              ? AppColors.darkTextPrimary
              : context.uiInk,
    );

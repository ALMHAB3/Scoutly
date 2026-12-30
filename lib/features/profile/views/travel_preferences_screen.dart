import 'package:flutter/material.dart';

import '../../../global_widgets/app_snackbar.dart';
import '../../../l10n/app_localizations.dart';
import '../../../global_widgets/ui/ui.dart';
import '../view_models/travel_preferences_view_model.dart';
import 'widgets/preference_fields.dart';

class TravelPreferencesScreen extends StatefulWidget {
  const TravelPreferencesScreen(
      {super.key, this.create = TravelPreferencesViewModel.new});

  final TravelPreferencesViewModel Function() create;

  @override
  State<TravelPreferencesScreen> createState() =>
      _TravelPreferencesScreenState();
}

class _TravelPreferencesScreenState extends State<TravelPreferencesScreen> {
  late final _viewModel = widget.create();
  final _destinationController = TextEditingController();
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!await _viewModel.load() || !mounted) return;
    _destinationController.text = _viewModel.preferences.preferredDestination;
  }

  Future<void> _save() async {
    final result =
        await _viewModel.save(destination: _destinationController.text);
    if (result == null || !mounted) return;
    if (result.isSuccess) {
      AppSnackbar.success(
          context, AppLocalizations.of(context).travelPreferencesSaved);
    } else {
      AppSnackbar.error(context, result.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final preferences = _viewModel.preferences;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.travelPreferencesTitle)),
      body: _viewModel.isLoading
          ? const Center(child: ScoutlyLoadingIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (_viewModel.loadFailed) ...[
                  Text(l10n.travelPreferencesLoadError,
                      style: TextStyle(color: context.uiDanger)),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(l10n.retry),
                      variant: AppButtonVariant.text,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                PreferenceSection(
                  title: l10n.travelBudgetLabel,
                  child: BudgetChoice(
                    value: preferences.budgetLevel,
                    onChanged: (value) => _viewModel.preferences =
                        preferences.copyWith(budgetLevel: value),
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title: l10n.travelPaceLabel,
                  child: PaceChoice(
                    value: preferences.travelPace,
                    onChanged: (value) => _viewModel.preferences =
                        preferences.copyWith(travelPace: value),
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title: l10n.travelDurationLabel(preferences.tripDurationDays),
                  child: Slider(
                    value: preferences.tripDurationDays.toDouble(),
                    min: 1,
                    max: 30,
                    divisions: 29,
                    label: '${preferences.tripDurationDays}',
                    semanticFormatterCallback: (value) =>
                        l10n.travelDurationLabel(value.round()),
                    onChanged: (value) => _viewModel.preferences =
                        preferences.copyWith(tripDurationDays: value.round()),
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title: l10n.travelersLabel,
                  child: Row(
                    children: [
                      IconButton.outlined(
                        tooltip: l10n.decrease,
                        onPressed: preferences.travelers > 1
                            ? () => _viewModel.preferences = preferences
                                .copyWith(travelers: preferences.travelers - 1)
                            : null,
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text('${preferences.travelers}',
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      IconButton.outlined(
                        tooltip: l10n.increase,
                        onPressed: preferences.travelers < 12
                            ? () => _viewModel.preferences = preferences
                                .copyWith(travelers: preferences.travelers + 1)
                            : null,
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title: l10n.travelDestinationLabel,
                  child: TextField(
                    controller: _destinationController,
                    maxLength: 255,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      hintText: l10n.travelDestinationHint,
                      prefixIcon: const Icon(Icons.place_outlined),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title: l10n.travelInterestsLabel,
                  child: InterestsChoice(
                    selected: preferences.interests,
                    onChanged: (interests) => _viewModel.preferences =
                        preferences.copyWith(interests: interests),
                  ),
                ),
                const SizedBox(height: 24),
                AppButton.icon(
                  onPressed: _viewModel.isSaving ? null : _save,
                  icon: _viewModel.isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: ScoutlyLoadingIndicator(),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(l10n.saveChanges),
                  expand: false,
                ),
              ],
            ),
    );
  }
}

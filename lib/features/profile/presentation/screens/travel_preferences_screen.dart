import 'package:flutter/material.dart';

import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/travel_preferences.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../widgets/preference_fields.dart';

class TravelPreferencesScreen extends StatefulWidget {
  const TravelPreferencesScreen({super.key});

  @override
  State<TravelPreferencesScreen> createState() =>
      _TravelPreferencesScreenState();
}

class _TravelPreferencesScreenState extends State<TravelPreferencesScreen> {
  final _destinationController = TextEditingController();
  TravelPreferences _preferences = const TravelPreferences();
  bool _isLoading = true;
  bool _isSaving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _destinationController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await ApiService.instance.getTravelPreferences();
    if (!mounted) return;
    if (result.isSuccess && result.data != null) {
      setState(() {
        _preferences = result.data!;
        _destinationController.text = _preferences.preferredDestination;
        _loadError = null;
        _isLoading = false;
      });
    } else {
      setState(() {
        _loadError = result.errorMessage;
        _isLoading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    final result = await ApiService.instance.saveTravelPreferences(
      _preferences.copyWith(
        preferredDestination: _destinationController.text.trim(),
      ),
    );
    if (!mounted) return;
    setState(() => _isSaving = false);
    if (result.isSuccess && result.data != null) {
      setState(() => _preferences = result.data!);
      AppSnackbar.success(
          context, AppLocalizations.of(context).travelPreferencesSaved);
    } else {
      AppSnackbar.error(
        context,
        result.errorMessage ?? AppLocalizations.of(context).genericError,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.travelPreferencesTitle)),
      body: _isLoading
          ? const Center(child: ScoutlyLoadingIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (_loadError != null) ...[
                  Text(l10n.travelPreferencesLoadError,
                      style: TextStyle(color: context.uiDanger)),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppButton.icon(
                      onPressed: () {
                        setState(() => _isLoading = true);
                        _load();
                      },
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
                    value: _preferences.budgetLevel,
                    onChanged: (value) => setState(() => _preferences =
                        _preferences.copyWith(budgetLevel: value)),
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title: l10n.travelPaceLabel,
                  child: PaceChoice(
                    value: _preferences.travelPace,
                    onChanged: (value) => setState(() => _preferences =
                        _preferences.copyWith(travelPace: value)),
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title:
                      l10n.travelDurationLabel(_preferences.tripDurationDays),
                  child: Slider(
                    value: _preferences.tripDurationDays.toDouble(),
                    min: 1,
                    max: 30,
                    divisions: 29,
                    label: '${_preferences.tripDurationDays}',
                    semanticFormatterCallback: (value) =>
                        l10n.travelDurationLabel(value.round()),
                    onChanged: (value) => setState(() => _preferences =
                        _preferences.copyWith(tripDurationDays: value.round())),
                  ),
                ),
                const SizedBox(height: 16),
                PreferenceSection(
                  title: l10n.travelersLabel,
                  child: Row(
                    children: [
                      IconButton.outlined(
                        tooltip: l10n.decrease,
                        onPressed: _preferences.travelers > 1
                            ? () => setState(() => _preferences =
                                _preferences.copyWith(
                                    travelers: _preferences.travelers - 1))
                            : null,
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Text('${_preferences.travelers}',
                            style: Theme.of(context).textTheme.titleMedium),
                      ),
                      IconButton.outlined(
                        tooltip: l10n.increase,
                        onPressed: _preferences.travelers < 12
                            ? () => setState(() => _preferences =
                                _preferences.copyWith(
                                    travelers: _preferences.travelers + 1))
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
                    selected: _preferences.interests,
                    onChanged: (interests) => setState(() => _preferences =
                        _preferences.copyWith(interests: interests)),
                  ),
                ),
                const SizedBox(height: 24),
                AppButton.icon(
                  onPressed: _isSaving ? null : _save,
                  icon: _isSaving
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

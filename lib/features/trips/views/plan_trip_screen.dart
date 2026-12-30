import 'package:flutter/material.dart';

import '../../../core/constants/libyan_cities.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../chatbot/views/widgets/itinerary_plan_card.dart';
import '../../profile/views/widgets/preference_fields.dart';
import '../view_models/plan_trip_view_model.dart';
import 'saved_plans_screen.dart';

/// Plans the days of a trip from a form, without the AI chat. The server
/// makes the plan, so both give the same one.
class PlanTripScreen extends StatefulWidget {
  const PlanTripScreen({
    super.key,
    this.showTiles = true,
    this.create = PlanTripViewModel.new,
  });

  /// Tests turn the map tiles off.
  final bool showTiles;
  final PlanTripViewModel Function() create;

  @override
  State<PlanTripScreen> createState() => _PlanTripScreenState();
}

class _PlanTripScreenState extends State<PlanTripScreen> {
  late final _viewModel = widget.create();
  final _resultKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _viewModel.load();
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _viewModel.startDate ?? today,
      firstDate: today,
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (picked != null && mounted) _viewModel.startDate = picked;
  }

  Future<void> _plan() async {
    if (!_viewModel.isComplete) {
      AppSnackbar.error(context, AppLocalizations.of(context).planTripMissing);
      return;
    }
    final result = await _viewModel.plan();
    if (result == null || !mounted) return;
    if (result.isFailure) {
      AppSnackbar.error(context, result.errorMessage!);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final shown = _resultKey.currentContext;
      if (shown != null) {
        Scrollable.ensureVisible(shown,
            duration: const Duration(milliseconds: 300));
      }
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final kept = await _viewModel.save();
    if (!mounted) return;
    kept
        ? AppSnackbar.success(context, l10n.planSaved)
        : AppSnackbar.error(context, l10n.planSaveFailed);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(),
      );

  Widget _page() {
    final l10n = AppLocalizations.of(context);
    final planning = _viewModel.isPlanning;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.planTripTitle),
        actions: [
          IconButton(
            key: const ValueKey('plan-trip-saved'),
            tooltip: l10n.savedPlansTitle,
            onPressed: () => SavedPlansScreen.open(context),
            icon: const Icon(Icons.bookmarks_outlined),
          ),
        ],
      ),
      body: _viewModel.isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AbsorbPointer(absorbing: planning, child: _form(l10n)),
                  const SizedBox(height: 24),
                  AppButton.icon(
                    key: const ValueKey('plan-trip-create'),
                    onPressed: planning ? null : _plan,
                    loading: planning,
                    icon: const Icon(Icons.edit_calendar_rounded),
                    label: Text(l10n.planTripCreate),
                  ),
                  if (_viewModel.hasAnswer) ...[
                    const SizedBox(height: 16),
                    KeyedSubtree(key: _resultKey, child: _answer(l10n)),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _form(AppLocalizations l10n) {
    final language = Localizations.localeOf(context).languageCode;
    final form = _viewModel;
    final preferences = form.preferences;
    final startDate = form.startDate;
    const gap = SizedBox(height: 16);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferenceSection(
          title: l10n.planTripCity,
          child: DropdownButtonFormField<String>(
            key: const ValueKey('plan-trip-city'),
            initialValue: form.city,
            isExpanded: true,
            menuMaxHeight: 360,
            hint: Text(l10n.planTripCityHint),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.place_outlined),
              border: OutlineInputBorder(),
            ),
            items: [
              for (final city in libyanCities)
                DropdownMenuItem(
                  value: city.name,
                  child: Text(language == 'ar' ? city.nameAr : city.name),
                ),
            ],
            onChanged: (city) => form.city = city,
          ),
        ),
        gap,
        PreferenceSection(
          title: l10n.planTripDays,
          child: PreferenceChoice<int>(
            options: {
              for (var day = 1; day <= PlanTripViewModel.maxDays; day++)
                day: '$day',
            },
            value: form.days,
            onChanged: (days) => form.days = days,
          ),
        ),
        gap,
        PreferenceSection(
          title: l10n.planTripStart,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AppButton.icon(
                      onPressed: _pickDate,
                      variant: AppButtonVariant.text,
                      icon: const Icon(Icons.calendar_today_rounded, size: 18),
                      label: Text(startDate == null
                          ? l10n.planTripPickDate
                          : MaterialLocalizations.of(context)
                              .formatFullDate(startDate)),
                    ),
                  ),
                  if (startDate != null)
                    IconButton(
                      tooltip: l10n.clear,
                      onPressed: () => form.startDate = null,
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
              if (startDate == null) _hint(l10n.planTripStartHint),
            ],
          ),
        ),
        gap,
        PreferenceSection(
          title: l10n.travelInterestsLabel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InterestsChoice(
                selected: preferences.interests,
                onChanged: (interests) => form.preferences =
                    preferences.copyWith(interests: interests),
              ),
              const SizedBox(height: 4),
              _hint(l10n.planTripInterestsHint),
            ],
          ),
        ),
        gap,
        PreferenceSection(
          title: l10n.travelPaceLabel,
          child: PaceChoice(
            value: preferences.travelPace,
            onChanged: (pace) =>
                form.preferences = preferences.copyWith(travelPace: pace),
          ),
        ),
        gap,
        PreferenceSection(
          title: l10n.travelBudgetLabel,
          child: BudgetChoice(
            value: preferences.budgetLevel,
            onChanged: (budget) =>
                form.preferences = preferences.copyWith(budgetLevel: budget),
          ),
        ),
      ],
    );
  }

  Widget _hint(String text) =>
      Text(text, style: TextStyle(fontSize: 12, color: context.uiMuted));

  Widget _answer(AppLocalizations l10n) {
    final plan = _viewModel.itinerary;
    if (plan == null) {
      return AppEmptyState(
        icon: Icons.event_busy_rounded,
        title: l10n.planTripEmpty,
        body: _viewModel
            .warnings(Localizations.localeOf(context).languageCode)
            .join('\n'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ItineraryPlanCard(plan: plan, showTiles: widget.showTiles),
        AppButton.icon(
          key: const ValueKey('plan-trip-save'),
          onPressed: _viewModel.isSaved ? null : _save,
          loading: _viewModel.isSaving,
          icon: Icon(_viewModel.isSaved
              ? Icons.bookmark_added_rounded
              : Icons.bookmark_add_outlined),
          label: Text(_viewModel.isSaved ? l10n.planSaved : l10n.savePlan),
        ),
        const SizedBox(height: 8),
        _hint(l10n.planTripDeviceOnly),
      ],
    );
  }
}

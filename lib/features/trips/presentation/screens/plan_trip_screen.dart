import 'package:flutter/material.dart';

import '../../../../core/constants/libyan_cities.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/itinerary_plan.dart';
import '../../../../models/travel_preferences.dart';
import '../../../chatbot/presentation/widgets/itinerary_plan_card.dart';
import '../../../profile/presentation/widgets/preference_fields.dart';

/// Plans the days of a trip from a form, without the AI chat. The server
/// makes the plan, so both give the same one.
class PlanTripScreen extends StatefulWidget {
  /// Tests turn the map tiles off.
  final bool showTiles;

  const PlanTripScreen({super.key, this.showTiles = true});

  @override
  State<PlanTripScreen> createState() => _PlanTripScreenState();
}

class _PlanTripScreenState extends State<PlanTripScreen> {
  static const _maxDays = 7;

  final _resultKey = GlobalKey();
  bool _loadingPreferences = true;
  bool _planning = false;
  String? _city;
  int? _days;
  DateTime? _startDate;
  TravelPreferences _preferences = const TravelPreferences();
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  /// The saved preferences only fill the form in, so it opens without them.
  Future<void> _loadPreferences() async {
    final result = await ApiService.instance.getTravelPreferences();
    if (!mounted) return;
    setState(() {
      _loadingPreferences = false;
      final saved = result.data;
      if (saved == null) return;
      _preferences = saved;
      final wanted = saved.preferredDestination.trim().toLowerCase();
      for (final city in libyanCities) {
        if (city.name.toLowerCase() == wanted || city.nameAr == wanted) {
          _city = city.name;
        }
      }
    });
  }

  /// A plan on screen always belongs to the choices above it.
  void _change(VoidCallback change) => setState(() {
        change();
        _result = null;
      });

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate ?? today,
      firstDate: today,
      lastDate: DateTime(now.year + 1, now.month, now.day),
    );
    if (picked != null && mounted) _change(() => _startDate = picked);
  }

  Future<void> _plan() async {
    final city = _city;
    final days = _days;
    if (city == null || days == null) {
      AppSnackbar.error(context, AppLocalizations.of(context).planTripMissing);
      return;
    }
    setState(() {
      _planning = true;
      _result = null;
    });
    final result = await ApiService.instance.planItinerary(
      city: city,
      days: days,
      interests: _preferences.interests,
      budget: _preferences.budgetLevel,
      pace: _preferences.travelPace,
      startDate: _startDate,
    );
    if (!mounted) return;
    setState(() {
      _planning = false;
      _result = result.data;
    });
    if (result.isFailure) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).genericError);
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.planTripTitle)),
      body: _loadingPreferences
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AbsorbPointer(absorbing: _planning, child: _form(l10n)),
                  const SizedBox(height: 24),
                  AppButton.icon(
                    key: const ValueKey('plan-trip-create'),
                    onPressed: _planning ? null : _plan,
                    loading: _planning,
                    icon: const Icon(Icons.edit_calendar_rounded),
                    label: Text(l10n.planTripCreate),
                  ),
                  if (result != null) ...[
                    const SizedBox(height: 16),
                    KeyedSubtree(key: _resultKey, child: _answer(l10n, result)),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _form(AppLocalizations l10n) {
    final language = Localizations.localeOf(context).languageCode;
    final startDate = _startDate;
    const gap = SizedBox(height: 16);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferenceSection(
          title: l10n.planTripCity,
          child: DropdownButtonFormField<String>(
            key: const ValueKey('plan-trip-city'),
            initialValue: _city,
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
            onChanged: (city) => _change(() => _city = city),
          ),
        ),
        gap,
        PreferenceSection(
          title: l10n.planTripDays,
          child: PreferenceChoice<int>(
            options: {for (var day = 1; day <= _maxDays; day++) day: '$day'},
            value: _days,
            onChanged: (days) => _change(() => _days = days),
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
                      onPressed: () => _change(() => _startDate = null),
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
                selected: _preferences.interests,
                onChanged: (interests) => _change(() =>
                    _preferences = _preferences.copyWith(interests: interests)),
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
            value: _preferences.travelPace,
            onChanged: (pace) => _change(
                () => _preferences = _preferences.copyWith(travelPace: pace)),
          ),
        ),
        gap,
        PreferenceSection(
          title: l10n.travelBudgetLabel,
          child: BudgetChoice(
            value: _preferences.budgetLevel,
            onChanged: (budget) => _change(() =>
                _preferences = _preferences.copyWith(budgetLevel: budget)),
          ),
        ),
      ],
    );
  }

  Widget _hint(String text) =>
      Text(text, style: TextStyle(fontSize: 12, color: context.uiMuted));

  Widget _answer(AppLocalizations l10n, Map<String, dynamic> result) {
    final plan = ItineraryPlan.tryParse(result);
    if (plan == null) {
      return AppEmptyState(
        icon: Icons.event_busy_rounded,
        title: l10n.planTripEmpty,
        body: ItineraryPlan.warningsOf(
                result, Localizations.localeOf(context).languageCode)
            .join('\n'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ItineraryPlanCard(plan: plan, showTiles: widget.showTiles),
        _hint(l10n.planTripNotSaved),
      ],
    );
  }
}

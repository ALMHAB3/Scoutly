import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/booking/booking_desk.dart';
import '../../../global_widgets/booking_checkout.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/hotel_destination_suggestion.dart';
import '../../../routes/app_routes.dart';
import '../../notifications/views/notifications_screen.dart';
import '../view_models/hotel_search_view_model.dart';
import 'hotel_labels.dart';
import 'widgets/hotel_date_card.dart';
import 'widgets/hotel_destination_field.dart';

/// Where, when and for whom a hotel is wanted.
class HotelSearchScreen extends StatefulWidget {
  const HotelSearchScreen({
    super.key,
    this.initialCity,
    this.create = HotelSearchViewModel.new,
  });

  /// Fills the field of the place, from an offer or the last search.
  final String? initialCity;
  final HotelSearchViewModel Function({String? city}) create;

  @override
  State<HotelSearchScreen> createState() => _HotelSearchScreenState();
}

class _HotelSearchScreenState extends State<HotelSearchScreen> {
  late final _viewModel = widget.create(city: widget.initialCity);
  late final _city = TextEditingController(text: _viewModel.text);
  final _focus = FocusNode();

  String get _language => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    _viewModel.addListener(_showText);
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _city.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// A chosen place replaces what was typed.
  void _showText() {
    if (_city.text != _viewModel.text) _city.text = _viewModel.text;
  }

  void _choose(HotelDestinationSuggestion place) {
    _viewModel.choose(place, language: _language);
    _focus.unfocus();
  }

  BookingSaver _waiting(String city) => savingOverlay(context,
      title: AppLocalizations.of(context).hotelSearching, subtitle: city);

  void _openResults() => Navigator.pushNamed(context, AppRoutes.hotelResults,
      arguments: _viewModel.results);

  Future<void> _search() async {
    final found =
        await _viewModel.search(language: _language, waiting: _waiting);
    if (found && mounted) _openResults();
  }

  Future<void> _searchNearby() async {
    final found = await _viewModel.searchNearby(
      language: _language,
      unknownPlace: AppLocalizations.of(context).hotelNearbyTitle,
      waiting: (city) {
        _focus.unfocus();
        return _waiting(city);
      },
    );
    if (found && mounted) _openResults();
  }

  Future<void> _pickDates() async {
    // The page may have been open since yesterday.
    _viewModel.setDates(_viewModel.checkIn, _viewModel.checkOut);
    final (:first, :last) = _viewModel.bookable;
    final range = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDateRange: DateTimeRange(
        start: _viewModel.checkIn,
        end: _viewModel.checkOut,
      ),
    );
    if (range != null && mounted) _viewModel.setDates(range.start, range.end);
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    final l10n = AppLocalizations.of(context);
    final labels = HotelLabels(l10n);

    return Scaffold(
      backgroundColor: context.uiPageBackground,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.maybePop(context),
                  icon: Icon(Icons.arrow_back_rounded, color: context.uiInk),
                ),
                const Spacer(),
                IconButton(
                  tooltip: l10n.notificationsTitle,
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationsScreen(),
                    ),
                  ),
                  icon: Icon(Icons.notifications_none_rounded,
                      color: context.uiInk),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '${labels.findYour}\n'),
                TextSpan(
                  text: labels.perfectStay,
                  style: TextStyle(color: context.uiPrimary),
                ),
              ]),
              style: TextStyle(
                fontSize: 30,
                height: 1.15,
                fontWeight: FontWeight.w800,
                color: context.uiInk,
              ),
            ).animate().fade(duration: 250.ms),
            const SizedBox(height: 18),
            HotelDestinationField(
              viewModel: _viewModel,
              city: _city,
              focus: _focus,
              onUseLocation: _searchNearby,
            ),
            HotelDestinationList(viewModel: _viewModel, onChoose: _choose),
            HotelSearchProblems(viewModel: _viewModel),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: HotelDateCard(
                  label: labels.checkIn,
                  date: labels.weekdayDate(_viewModel.checkIn),
                  icon: Icons.login_rounded,
                  onTap: _pickDates,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: HotelDateCard(
                  label: labels.checkOut,
                  date: labels.weekdayDate(_viewModel.checkOut),
                  icon: Icons.logout_rounded,
                  onTap: _pickDates,
                ),
              ),
            ]).animate().fade(delay: 80.ms),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  AppCounter(
                    icon: Icons.bed_rounded,
                    label: labels.rooms,
                    value: _viewModel.rooms,
                    min: 1,
                    max: HotelSearchViewModel.mostRooms,
                    onChanged: _viewModel.setRooms,
                  ),
                  Divider(height: 1, color: context.uiBorder),
                  AppCounter(
                    icon: Icons.people_outline_rounded,
                    label: labels.guests,
                    value: _viewModel.guests,
                    min: _viewModel.rooms,
                    max: HotelSearchViewModel.mostGuests,
                    onChanged: _viewModel.setGuests,
                  ),
                ],
              ),
            ).animate().fade(delay: 140.ms),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.nights_stay_rounded,
                    color: context.uiPrimary, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    labels.stay(
                        _viewModel.nights, _viewModel.rooms, _viewModel.guests),
                    style: TextStyle(
                      color: context.uiPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppButton.label(
                  key: const ValueKey('hotel-search'),
                  text: _viewModel.isSearching
                      ? l10n.hotelSearching
                      : labels.searchHotels,
                  loading: _viewModel.isSearching,
                  onPressed: _viewModel.isBusy ? null : _search,
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 50,
                  child: AppButton.icon(
                    onPressed: _viewModel.isBusy ? null : _searchNearby,
                    icon: _viewModel.isLocating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: ScoutlyLoadingIndicator())
                        : const Icon(Icons.near_me_outlined),
                    label: Text(labels.searchNearby),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    variant: AppButtonVariant.secondary,
                  ),
                ),
              ],
            ).animate().fade(delay: 200.ms),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/flight_search.dart';
import '../../../models/travel_package_model.dart';
import '../../flight_booking/views/flight_search_screen.dart';
import '../../../global_widgets/ui/ui.dart';
import '../view_models/last_search_view_model.dart';
import 'widgets/suggestion_card.dart';

/// Suggests a search before a new one is typed: the place of the offer that
/// was open, else the last search.
class SearchFlightsScreen extends StatelessWidget {
  const SearchFlightsScreen(
      {super.key, this.create = LastSearchViewModel.flight});

  final LastSearchViewModel<FlightDestination> Function() create;

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => create()..load(),
        builder: _page,
      );

  Widget _page(
      BuildContext context, LastSearchViewModel<FlightDestination> search) {
    final l10n = AppLocalizations.of(context);
    final last = search.last;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final languageCode = Localizations.localeOf(context).languageCode;
    final package =
        ModalRoute.of(context)?.settings.arguments as TravelPackage?;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.searchFlights)),
      body: search.isLoading
          ? const Center(child: ScoutlyLoadingIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (package != null)
                    SuggestionCard(
                      isDark: isDark,
                      icon: Icons.card_travel_rounded,
                      color: AppColors.accentPurple,
                      title: l10n.tripsSuggestedFromPackage,
                      subtitle:
                          '${package.displayLocation(languageCode)}${languageCode == 'ar' ? '، ' : ', '}${package.displayCountry(languageCode)}',
                      buttonLabel: l10n.tripsSearchFlightsTo(
                        package.displayLocation(
                          languageCode,
                        ),
                      ),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FlightSearchScreen(
                            start: FlightSearchRouteArgs(
                                destinationCity: package.location),
                          ),
                        ),
                      ),
                    ).animate().fade().slideY(begin: 0.05, end: 0)
                  else if (last != null)
                    SuggestionCard(
                      isDark: isDark,
                      icon: Icons.history_rounded,
                      color: AppColors.primary,
                      title: l10n.tripsRepeatLastSearch,
                      subtitle: '${last.code} · ${last.city}',
                      buttonLabel: l10n.tripsSearchFlightsTo(last.city),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FlightSearchScreen(
                            start: FlightSearchRouteArgs(
                                destinationCode: last.code,
                                destinationCity: last.city),
                          ),
                        ),
                      ),
                    ).animate().fade().slideY(begin: 0.05, end: 0),
                  const SizedBox(height: 20),
                  AppButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FlightSearchScreen()),
                    ),
                    icon: const Icon(Icons.search_rounded),
                    label: Text(l10n.tripsGoToFlightSearch),
                    variant: AppButtonVariant.secondary,
                  ).animate().fade(delay: 100.ms),
                ],
              ),
            ),
    );
  }
}

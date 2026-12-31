import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../routes/app_routes.dart';
import '../view_models/favorites_view_model.dart';

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.favorites)),
      body: ViewModelBuilder(
        create: FavoritesViewModel.new,
        builder: (context, favorites) {
          final favs = favorites.places;
          return ScoutlyRefreshIndicator(
            onRefresh: favorites.refresh,
            child: favs.isEmpty
                ? PullableState(
                    child: AppEmptyState(
                    icon: Icons.bookmark_border_rounded,
                    title: l10n.noFavorites,
                    body: l10n.noFavoritesSubtitle,
                    actions: [
                      AppButton.label(
                        text: l10n.explore,
                        expand: false,
                        onPressed: () =>
                            Navigator.pushNamed(context, AppRoutes.attractions),
                      ),
                    ],
                  ))
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                    itemCount: favs.length,
                    itemBuilder: (_, i) {
                      final fav = favs[i];
                      return Dismissible(
                        key: Key(fav.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: AlignmentDirectional.centerEnd,
                          padding: const EdgeInsetsDirectional.only(end: 20),
                          decoration: BoxDecoration(
                              color: AppColors.accentRed.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(16)),
                          child: Icon(Icons.bookmark_remove_rounded,
                              color: context.uiDanger),
                        ),
                        onDismissed: (_) => favorites.remove(fav),
                        child: AppCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          shadow: false,
                          child: Row(
                            children: [
                              Container(
                                width: 50,
                                height: 50,
                                decoration: BoxDecoration(
                                  gradient: AppColors.destinationGradients[i %
                                      AppColors.destinationGradients.length],
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(_typeIcon(fav.type),
                                    color: AppColors.white, size: 24),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(fav.title,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14)),
                                    const SizedBox(height: 3),
                                    Text(fav.subtitle,
                                        style: TextStyle(
                                            fontSize: 12,
                                            color: context.uiMuted)),
                                  ],
                                ),
                              ),
                              GestureDetector(
                                onTap: () => favorites.remove(fav),
                                child: Icon(Icons.bookmark_rounded,
                                    color: context.uiPrimary, size: 22),
                              ),
                            ],
                          ),
                        )
                            .animate(delay: Duration(milliseconds: 60 * i))
                            .fade()
                            .slideY(begin: 0.05, end: 0),
                      );
                    },
                  ),
          );
        },
      ),
    );
  }

  IconData _typeIcon(String type) => switch (type) {
        'hotel' => Icons.hotel_rounded,
        'attraction' => Icons.photo_camera_rounded,
        'restaurant' => Icons.restaurant_rounded,
        'car' => Icons.directions_car_rounded,
        _ => Icons.location_on_rounded,
      };
}

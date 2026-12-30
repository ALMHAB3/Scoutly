import '../../../../core/utils/price_format.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../favorites/data/favorites_store.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/app_shell.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/booking_load_error.dart';
import '../../../../global_widgets/payment_checkout_screen.dart';
import '../../../notifications/data/notifications_store.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../../../models/map_search_result.dart';
import '../../../nearby/presentation/screens/places_map_screen.dart';
import '../../../../models/booking_model.dart';
import '../../../../routes/app_routes.dart';
import '../attraction_category.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/favorite_place.dart';

class AttractionDetailScreen extends StatefulWidget {
  const AttractionDetailScreen({super.key});

  @override
  State<AttractionDetailScreen> createState() => _AttractionDetailScreenState();
}

class _AttractionDetailScreenState extends State<AttractionDetailScreen> {
  AttractionModel? _attraction;
  bool _isBooking = false;
  bool _visitRecorded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attraction ??=
        ModalRoute.of(context)?.settings.arguments as AttractionModel?;
    final attraction = _attraction;
    if (attraction != null && !_visitRecorded) {
      _visitRecorded = true;
      if (!attraction.isExternal) {
        unawaited(_recordVisit(attraction.id));
      }
    }
  }

  Future<void> _recordVisit(String attractionId) async {
    try {
      await ApiService.instance.recordAttractionVisit(attractionId);
    } catch (error) {
      debugPrint('Could not record place visit: $error');
    }
  }

  Future<void> _bookTicket() async {
    if (_isBooking) return;
    setState(() => _isBooking = true);
    try {
      await _bookTicketOnce();
    } finally {
      if (mounted) setState(() => _isBooking = false);
    }
  }

  Future<void> _bookTicketOnce() async {
    final a = _attraction;
    if (a == null) {
      AppSnackbar.error(context, AppLocalizations.of(context).genericError);
      return;
    }
    final ref =
        'ZT-A-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
    final l10n = AppLocalizations.of(context);
    final languageCode = Localizations.localeOf(context).languageCode;
    final today = DateTime.now();
    final visitDate = DateTime(today.year, today.month, today.day + 1);
    final visitEnd = visitDate.add(const Duration(days: 1));

    final availability = await ApiService.instance.checkBookingAvailability(
      type: BookingType.attraction,
      title: a.displayName(languageCode),
      startDate: visitDate,
      endDate: visitEnd,
    );
    if (!mounted) return;
    if (availability.isFailure || availability.data != true) {
      AppSnackbar.error(
        context,
        availability.isFailure
            ? availability.errorMessage ?? l10n.genericError
            : l10n.bookingScheduleConflict,
      );
      return;
    }

    // لو النشاط مجاني (entryFee = null أو صفر) نتخطى الدفع تمامًا.
    int? paymentAttemptId;
    if (a.entryFee != null && a.entryFee! > 0) {
      final payment = await PaymentCheckoutScreen.start(context,
          amountUsd: a.entryFee!,
          description: a.displayName(languageCode),
          referenceId: ref);
      if (!mounted) return;
      if (payment?.paid != true) {
        AppSnackbar.error(
            context, PaymentCheckoutScreen.unpaidMessage(l10n));
        return;
      }
      paymentAttemptId = payment?.attemptId;
    }

    final booking = BookingModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: BookingType.attraction,
      title: a.displayName(languageCode),
      subtitle: a.displayCity(languageCode),
      date: visitDate,
      endDate: visitEnd,
      price: a.entryFee,
      refCode: ref,
      status: 'upcoming',
      imageUrl: a.imageUrl,
      partnerListingId: a.partnerListingId,
    );
    final createResult = await ApiService.instance.createBooking(
      booking,
      paymentAttemptId: paymentAttemptId,
    );
    if (!mounted) return;
    if (createResult.isFailure) {
      AppSnackbar.error(
        context,
        PaymentCheckoutScreen.bookingFailedMessage(
          l10n,
          createResult.errorMessage,
          attemptId: paymentAttemptId,
        ),
      );
      return;
    }
    AppSnackbar.success(context, l10n.attractionTicketBookedSuccess);
    unawaited(NotificationsStore.instance.refreshAfterBooking(
      title: l10n.notifBookingConfirmedTitle,
      subtitle: a.displayName(Localizations.localeOf(context).languageCode),
      bookingRef: ref,
    ));
    if (!mounted) return;
    AppShellTabController.goToTab(3); // تاب "رحلاتي" — عشان يشوف حجزه فورًا
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.home, (_) => false);
  }

  void _openOnMap(AttractionModel a, AppLocalizations l10n) {
    final hasCoordinates = a.latitude.isFinite &&
        a.longitude.isFinite &&
        !(a.latitude == 0 && a.longitude == 0);
    if (!hasCoordinates) {
      AppSnackbar.info(context, l10n.attractionLocationUnavailable);
      return;
    }
    final place = MapSearchResult(
      title: a.displayName(Localizations.localeOf(context).languageCode),
      address: a.displayLocation(Localizations.localeOf(context).languageCode),
      category: 'attraction',
      rating: a.rating > 0 ? a.rating : null,
      latitude: a.latitude,
      longitude: a.longitude,
      thumbnail: a.imageUrl,
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlacesMapScreen(places: [place], selectedPlace: place),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _attraction;
    if (a == null) return const BookingLoadError();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final description =
        a.displayDescription(Localizations.localeOf(context).languageCode);
    final gradientIndex =
        a.id.hashCode.abs() % AppColors.destinationGradients.length;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            stretch: true,
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            automaticallyImplyLeading: false,
            leading: Navigator.of(context).canPop()
                ? _OverlayIconButton(
                    // Mirrors automatically in Arabic (RTL).
                    icon: Icons.arrow_back_rounded,
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                  )
                : null,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(
                  a.displayName(Localizations.localeOf(context).languageCode),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.white,
                      shadows: [Shadow(blurRadius: 8)])),
              background: Stack(
                fit: StackFit.expand,
                children: [
                  AppNetworkImage(
                    url: a.imageUrl,
                    fallbackIcon: attractionCategoryIcon(a.category),
                    fallbackGradient:
                        AppColors.destinationGradients[gradientIndex],
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.overlayLight,
                          AppColors.overlayStrong
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              ListenableBuilder(
                listenable: FavoritesStore.instance,
                builder: (_, __) {
                  final isFav = FavoritesStore.instance.isFavorite(a.id);
                  return _OverlayIconButton(
                    tooltip:
                        isFav ? l10n.removeFromFavorites : l10n.addToFavorites,
                    icon: isFav
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    onPressed: () =>
                        FavoritesStore.instance.toggle(FavoritePlace(
                      id: a.id,
                      title: a.displayName(
                          Localizations.localeOf(context).languageCode),
                      subtitle: a.displayCity(
                          Localizations.localeOf(context).languageCode),
                      type: a.category == 'restaurant' || a.category == 'cafe'
                          ? a.category
                          : 'attraction',
                      latitude: a.latitude,
                      longitude: a.longitude,
                    )),
                  );
                },
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Location + rating
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(children: [
                        const Icon(Icons.place_rounded,
                            color: AppColors.accentPurple, size: 16),
                        const SizedBox(width: 4),
                        Text(
                            a.displayLocation(
                                Localizations.localeOf(context).languageCode),
                            style:
                                TextStyle(color: context.uiMuted, fontSize: 13))
                      ]),
                      if (a.rating > 0 && a.reviewCount > 0)
                        Row(children: [
                          const Icon(Icons.star_rounded,
                              color: AppColors.amber, size: 16),
                          Text('${a.rating} (${a.reviewCount})',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13))
                        ]),
                    ]).animate().fade(duration: 300.ms),
                const SizedBox(height: 16),

                // Tags
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _Tag(
                      attractionCategoryLabel(l10n, a.category),
                      attractionCategoryIcon(a.category),
                      AppColors.accentPurple),
                  if (a.isFree)
                    _Tag(l10n.free, Icons.money_off_rounded,
                        AppColors.accentGreen),
                  if (a.distanceKm != null)
                    _Tag('${a.distanceKm!.toStringAsFixed(1)} km',
                        Icons.near_me_rounded, AppColors.primary),
                ]).animate().fade(delay: 100.ms),
                const SizedBox(height: 20),

                // Description
                if (description.trim().isNotEmpty) ...[
                  Text(l10n.attractionAbout,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Text(description,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(height: 1.7))
                      .animate()
                      .fade(delay: 150.ms),
                  const SizedBox(height: 20),
                ],
                if (a.imageCredit != null) ...[
                  _PhotoCredit(a),
                  const SizedBox(height: 8),
                ],
                if (a.sourceAttribution != null) ...[
                  Text(
                    a.sourceAttribution!,
                    style: TextStyle(
                      color: context.uiMuted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Visiting hours
                if (a.openingHours != null) ...[
                  _InfoCard(
                      isDark: isDark,
                      title: l10n.attractionVisitingHours,
                      children: [
                        _InfoRow(l10n.openingHours, a.openingHours!),
                        if (a.bestTimeToVisit != null)
                          _InfoRow(l10n.attractionBestTimeToVisit,
                              a.bestTimeToVisit!),
                        _InfoRow(
                            l10n.attractionEntryFee,
                            a.isFree
                                ? l10n.free
                                : a.entryFee == null
                                    ? '—'
                                    : formatPrice(context, a.entryFee!)),
                      ]).animate().fade(delay: 200.ms),
                  const SizedBox(height: 28),
                ],

                // Book ticket
                if (!a.isFree)
                  AppButton.icon(
                    onPressed: _isBooking ? null : _bookTicket,
                    icon: _isBooking
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child:
                                ScoutlyLoadingIndicator(color: AppColors.white))
                        : const Icon(Icons.confirmation_num_rounded),
                    label: Text(_isBooking
                        ? l10n.attractionBooking
                        : l10n.attractionBookTicket(a.entryFee == null
                            ? '—'
                            : formatPrice(context, a.entryFee!))),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentPurple),
                  ).animate().fade(delay: 250.ms)
                else
                  AppButton.icon(
                    onPressed: () => _openOnMap(a, l10n),
                    icon: const Icon(Icons.map_rounded),
                    label: Text(l10n.attractionOpenOnMap),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentGreen),
                  ).animate().fade(delay: 250.ms),
                const SizedBox(height: 20),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

/// Photographer, license and links that the photo's license asks for.
class _PhotoCredit extends StatelessWidget {
  const _PhotoCredit(this.attraction);

  final AttractionModel attraction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.photoCredit(attraction.imageCredit!),
          style: TextStyle(color: context.uiMuted, fontSize: 12),
        ),
        Wrap(children: [
          for (final (label, address) in [
            (l10n.photoSourcePage, attraction.imageSourceUrl),
            (l10n.photoLicense, attraction.imageLicenseUrl),
          ])
            if (address != null && address.startsWith('https://'))
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(address),
                  mode: LaunchMode.externalApplication,
                ).catchError((_) => false),
                child: Text(label),
              ),
        ]),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  const _Tag(this.label, this.icon, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.2))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: context.uiAccent(color), size: 13),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(
                color: context.uiAccent(color),
                fontWeight: FontWeight.w600,
                fontSize: 12))
      ]),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final bool isDark;
  const _InfoCard(
      {required this.title, required this.children, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 10),
      AppCard(
        padding: const EdgeInsets.all(14),
        radius: 14,
        shadow: false,
        child: Column(children: children),
      ),
    ]);
  }
}

class _InfoRow extends StatelessWidget {
  final String label, value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: TextStyle(color: context.uiMuted, fontSize: 13)),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      );
}

/// Icon button with a dark translucent circle so it stays visible on top of
/// any photo, and on the solid app bar once the header collapses.
class _OverlayIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  const _OverlayIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        shape: const CircleBorder(
          side: BorderSide(color: Colors.white54),
        ),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: AppColors.white, size: 22),
          onPressed: onPressed,
        ),
      ),
    );
  }
}

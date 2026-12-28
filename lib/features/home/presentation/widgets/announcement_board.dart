import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/announcement_model.dart';
import '../../../../models/travel_package_model.dart';
import '../../../trips/presentation/widgets/offer_price.dart';

/// The admin's announcements, one per page. It moves on by itself, but not
/// while the user touches it, when another page covers this one, or when
/// animations are turned off.
class AnnouncementBoard extends StatefulWidget {
  const AnnouncementBoard({
    super.key,
    required this.announcements,
    required this.onOpenTarget,
    this.offers = const [],
  });

  static const interval = Duration(seconds: 6);

  final List<Announcement> announcements;

  /// Opens the app screen an announcement points to.
  final ValueChanged<Announcement> onOpenTarget;

  /// Where the price and discount of an announced offer come from.
  final List<TravelPackage> offers;

  @override
  State<AnnouncementBoard> createState() => _AnnouncementBoardState();
}

class _AnnouncementBoardState extends State<AnnouncementBoard> {
  final _pages = PageController(viewportFraction: .92);
  Timer? _timer;
  bool _touching = false;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant AnnouncementBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page >= widget.announcements.length) _page = 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(AnnouncementBoard.interval, (_) => _advance());
  }

  void _advance() {
    if (!mounted || _touching || !_pages.hasClients) return;
    if (widget.announcements.length < 2 ||
        !TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent == false ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _pages.animateToPage(
      (_page + 1) % widget.announcements.length,
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
    );
  }

  void _release() {
    _touching = false;
    _startTimer();
  }

  Future<void> _open(Announcement announcement) async {
    final follow = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AnnouncementSheet(
        announcement: announcement,
        offer: _offerOf(announcement),
      ),
    );
    if (follow != true || !mounted) return;
    if (announcement.target == AnnouncementTarget.url) {
      final uri = Uri.tryParse(announcement.linkUrl);
      if (uri == null || uri.scheme != 'https') return;
      await launchUrl(uri, mode: LaunchMode.externalApplication)
          .catchError((_) => false);
    } else {
      widget.onOpenTarget(announcement);
    }
  }

  TravelPackage? _offerOf(Announcement announcement) =>
      announcement.target == AnnouncementTarget.offer
          ? widget.offers
              .where((offer) => offer.id == announcement.offerId)
              .firstOrNull
          : null;

  @override
  Widget build(BuildContext context) {
    final items = widget.announcements;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.8);
    return Column(
      children: [
        SizedBox(
          height: 160 * scale,
          child: Listener(
            onPointerDown: (_) => _touching = true,
            onPointerUp: (_) => _release(),
            onPointerCancel: (_) => _release(),
            child: PageView.builder(
              controller: _pages,
              itemCount: items.length,
              onPageChanged: (page) => setState(() => _page = page),
              itemBuilder: (_, index) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _AnnouncementCard(
                  announcement: items[index],
                  offer: _offerOf(items[index]),
                  onTap: () => _open(items[index]),
                ),
              ),
            ),
          ),
        ),
        if (items.length > 1) ...[
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < items.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == _page ? context.uiPrimary : context.uiBorder,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({
    required this.announcement,
    required this.onTap,
    this.offer,
  });

  final Announcement announcement;
  final TravelPackage? offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final language = Localizations.localeOf(context).languageCode;
    final body = announcement.displayBody(language).trim();
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (announcement.imageUrl.isNotEmpty) ...[
              AppNetworkImage(
                url: ApiService.absoluteUrl(announcement.imageUrl),
                fallbackIcon: Icons.campaign_outlined,
              ),
              // Keeps white text readable on any photo.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.black.withValues(alpha: .3),
                      AppColors.black.withValues(alpha: .85),
                    ],
                  ),
                ),
              ),
            ] else
              PositionedDirectional(
                top: 14,
                end: 14,
                child: Icon(
                  Icons.campaign_outlined,
                  size: 36,
                  color: AppColors.white.withValues(alpha: .55),
                ),
              ),
            if (offer case final offer? when offer.discountPercent > 0)
              PositionedDirectional(
                top: 14,
                start: 14,
                child: DiscountBadge(offer: offer),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    announcement.displayTitle(language),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.white,
                      fontSize: 18,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (offer case final offer?) ...[
                    const SizedBox(height: 4),
                    OfferPrice(offer: offer, color: AppColors.white),
                  ] else if (body.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The whole announcement; pops true when the user follows its button.
class _AnnouncementSheet extends StatelessWidget {
  const _AnnouncementSheet({required this.announcement, this.offer});

  final Announcement announcement;
  final TravelPackage? offer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final body = announcement.displayBody(language).trim();
    final hasTarget = announcement.target != AnnouncementTarget.none;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (announcement.imageUrl.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AppNetworkImage(
                  url: ApiService.absoluteUrl(announcement.imageUrl),
                  fallbackIcon: Icons.campaign_outlined,
                  height: 190,
                ),
              ),
              const SizedBox(height: 16),
            ],
            Text(
              announcement.displayTitle(language),
              style: TextStyle(
                fontSize: 20,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: context.uiInk,
              ),
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                body,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.6,
                  color: context.uiMuted,
                ),
              ),
            ],
            if (offer case final offer?) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  if (offer.discountPercent > 0) ...[
                    DiscountBadge(offer: offer),
                    const SizedBox(width: 12),
                  ],
                  Expanded(child: OfferPrice(offer: offer)),
                ],
              ),
            ],
            if (hasTarget) ...[
              const SizedBox(height: 24),
              AppButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(announcementTargetLabel(l10n, announcement.target)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What the button of an announcement with this target says.
String announcementTargetLabel(
        AppLocalizations l10n, AnnouncementTarget target) =>
    switch (target) {
      AnnouncementTarget.none => l10n.announcementTargetNone,
      AnnouncementTarget.offers => l10n.announcementTargetOffers,
      AnnouncementTarget.offer => l10n.announcementTargetOffer,
      AnnouncementTarget.hotels => l10n.announcementTargetHotels,
      AnnouncementTarget.cars => l10n.announcementTargetCars,
      AnnouncementTarget.attractions => l10n.announcementTargetAttractions,
      AnnouncementTarget.visa => l10n.announcementTargetVisa,
      AnnouncementTarget.url => l10n.announcementTargetUrl,
    };

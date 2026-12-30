import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';
import '../../../../models/travel_package_model.dart';
import 'home_monuments_carousel.dart';
import 'travel_offer_card.dart';

class HomeSectionHeader extends StatelessWidget {
  const HomeSectionHeader(
      {super.key, required this.title, required this.onViewAll});

  final String title;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: context.uiInk,
              ),
            ),
          ),
          AppButton(
            onPressed: onViewAll,
            variant: AppButtonVariant.text,
            child: Text(l10n.viewAll),
          ),
        ],
      ),
    );
  }
}

class HomeMonumentsSection extends StatelessWidget {
  const HomeMonumentsSection({
    super.key,
    required this.monuments,
    required this.isLoading,
    required this.hasError,
    required this.onRetry,
    required this.onTap,
  });

  final List<AttractionModel> monuments;
  final bool isLoading;
  final bool hasError;
  final VoidCallback onRetry;
  final ValueChanged<AttractionModel> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (isLoading) {
      return const SizedBox(
        height: 190,
        child: Center(child: ScoutlyLoadingIndicator()),
      );
    }
    if (monuments.isEmpty) {
      return _SectionMessage(
        message: l10n.homeNoDestinations,
        retryLabel: hasError ? l10n.retry : null,
        onRetry: onRetry,
      );
    }
    return HomeMonumentsCarousel(monuments: monuments, onTap: onTap);
  }
}

class HomeOffersSection extends StatelessWidget {
  const HomeOffersSection({
    super.key,
    required this.offers,
    required this.isLoading,
    required this.hasError,
    required this.onRetry,
    required this.onTap,
  });

  final List<TravelPackage> offers;
  final bool isLoading;
  final bool hasError;
  final VoidCallback onRetry;
  final ValueChanged<TravelPackage> onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (isLoading) {
      return const SizedBox(
        height: 220,
        child: Center(child: ScoutlyLoadingIndicator()),
      );
    }
    if (offers.isEmpty) {
      return _SectionMessage(
        message: hasError ? l10n.homeOffersLoadError : l10n.homeNoOffers,
        retryLabel: hasError ? l10n.retry : null,
        onRetry: onRetry,
      );
    }
    return SizedBox(
      height: 286,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: offers.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final offer = offers[index];
          return SizedBox(
            width: 292,
            child: TravelOfferCard(
              package: offer,
              compact: true,
              onTap: () => onTap(offer),
            ),
          );
        },
      ),
    );
  }
}

class _SectionMessage extends StatelessWidget {
  const _SectionMessage({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String? retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Center(
        child: Column(
          children: [
            Text(message, textAlign: TextAlign.center),
            if (retryLabel != null)
              AppButton(
                onPressed: onRetry,
                variant: AppButtonVariant.text,
                child: Text(retryLabel!),
              ),
          ],
        ),
      ),
    );
  }
}

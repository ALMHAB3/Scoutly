import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../models/attraction_model.dart';
import '../../../../global_widgets/ui/ui.dart';

/// Landmark cards that move on by one card every few seconds and start over
/// at the end. The movement waits while the user scrolls the cards, and does
/// not run when another page covers this one or animations are turned off.
class HomeMonumentsCarousel extends StatefulWidget {
  const HomeMonumentsCarousel({
    super.key,
    required this.monuments,
    required this.onTap,
  });

  static const interval = Duration(seconds: 5);

  final List<AttractionModel> monuments;
  final ValueChanged<AttractionModel> onTap;

  @override
  State<HomeMonumentsCarousel> createState() => _HomeMonumentsCarouselState();
}

class _HomeMonumentsCarouselState extends State<HomeMonumentsCarousel> {
  static const _cardWidth = 220.0;
  static const _gap = 12.0;

  final _scroll = ScrollController();
  Timer? _timer;
  bool _touching = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(HomeMonumentsCarousel.interval, (_) => _advance());
  }

  void _advance() {
    if (!mounted || _touching || !_scroll.hasClients) return;
    if (!TickerMode.valuesOf(context).enabled ||
        ModalRoute.of(context)?.isCurrent == false ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    final position = _scroll.position;
    if (position.maxScrollExtent <= 0) return;
    const step = _cardWidth + _gap;
    final atEnd = position.pixels >= position.maxScrollExtent - 1;
    final next = ((position.pixels / step).round() + 1) * step;
    _scroll.animateTo(
      atEnd ? 0 : next.clamp(0, position.maxScrollExtent).toDouble(),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageCode = Localizations.localeOf(context).languageCode;
    return SizedBox(
      height: 216,
      child: Listener(
        onPointerDown: (_) => _touching = true,
        onPointerUp: (_) => _release(),
        onPointerCancel: (_) => _release(),
        child: ListView.separated(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: widget.monuments.length,
          separatorBuilder: (_, __) => const SizedBox(width: _gap),
          itemBuilder: (context, index) {
            final monument = widget.monuments[index];
            return SizedBox(
              width: _cardWidth,
              child: Material(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => widget.onTap(monument),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AppNetworkImage(
                          url: monument.imageUrl,
                          fallbackIcon: Icons.account_balance_rounded,
                          width: double.infinity,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              monument.displayName(languageCode),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: context.uiInk,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              monument.displayLocation(languageCode),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: context.uiMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// Leaves the cards the user scrolled to in place for a full interval.
  void _release() {
    _touching = false;
    _startTimer();
  }
}

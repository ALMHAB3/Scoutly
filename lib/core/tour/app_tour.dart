import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:showcaseview/showcaseview.dart';

import '../../l10n/app_localizations.dart';
import '../constants/app_colors.dart';
import '../../global_widgets/ui/ui.dart';

/// One-time tour on first open of the home tab: flight search, the visa
/// service, then the Scoutly AI assistant. Seen once per install; skipping
/// counts as seen.
class AppTour {
  AppTour._();

  static final GlobalKey search = GlobalKey(debugLabel: 'tour-search');
  static final GlobalKey visa = GlobalKey(debugLabel: 'tour-visa');
  static final GlobalKey assistant = GlobalKey(debugLabel: 'tour-assistant');

  static const String seenKey = 'feature_tour_seen_v1';

  /// Order the stops are shown in.
  static List<GlobalKey> get stops => [search, visa, assistant];

  static bool _registered = false;

  /// Called by the app shell; the targets only exist below it.
  static void register() {
    if (_registered) return;
    ShowcaseView.register(
      enableAutoScroll: true,
      blurValue: 0,
      onFinish: markSeen,
      onDismiss: (_) => markSeen(),
    );
    _registered = true;
  }

  static void unregister() {
    if (!_registered) return;
    ShowcaseView.get().unregister();
    _registered = false;
  }

  /// Starts the tour if this install hasn't seen it yet.
  static Future<void> startIfNew() async {
    if (!_registered || _inWidgetTest) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(seenKey) ?? false) return;
    if (!_registered) return;
    ShowcaseView.get().startShowCase(
      stops,
      delay: const Duration(milliseconds: 700),
    );
  }

  static Future<void> markSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(seenKey, true);
  }

  // Widget tests tap through the home screen; the tour's overlay would sit
  // on top of everything there.
  static bool get _inWidgetTest =>
      !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');
}

/// Marks [child] as a stop on the tour. Outside the app shell (no tour
/// registered) it is just [child].
class TourTarget extends StatelessWidget {
  const TourTarget({
    super.key,
    required this.tourKey,
    required this.title,
    required this.body,
    required this.child,
    this.isLast = false,
    this.radius = 16,
  });

  final GlobalKey tourKey;
  final String title;
  final String body;
  final Widget child;
  final bool isLast;
  final double radius;

  @override
  Widget build(BuildContext context) {
    if (!AppTour._registered) return child;
    final l10n = AppLocalizations.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final textTheme = Theme.of(context).textTheme;
    final align = rtl ? TextAlign.right : TextAlign.left;
    return Showcase(
      key: tourKey,
      title: title,
      description: body,
      titleTextAlign: align,
      descriptionTextAlign: align,
      titleAlignment: rtl
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      descriptionAlignment: rtl
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      titleTextStyle: TextStyle(
        fontFamily: textTheme.headlineLarge?.fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: context.uiInk,
      ),
      descTextStyle: TextStyle(
        fontFamily: textTheme.bodyMedium?.fontFamily,
        fontSize: 14,
        height: 1.45,
        color: context.uiMuted,
      ),
      tooltipBackgroundColor: AppColors.white,
      targetBorderRadius: BorderRadius.circular(radius),
      targetPadding: const EdgeInsets.all(6),
      overlayOpacity: 0.6,
      tooltipActionConfig: const TooltipActionConfig(
        alignment: MainAxisAlignment.spaceBetween,
        position: TooltipActionPosition.inside,
      ),
      tooltipActions: [
        if (!isLast)
          TooltipActionButton(
            type: TooltipDefaultActionType.skip,
            name: l10n.tourSkip,
            backgroundColor: Colors.transparent,
            textStyle: TextStyle(
              fontFamily: textTheme.labelLarge?.fontFamily,
              color: context.uiMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        TooltipActionButton(
          type: TooltipDefaultActionType.next,
          name: isLast ? l10n.tourDone : l10n.tourNext,
          backgroundColor: AppColors.primary,
          textStyle: TextStyle(
            fontFamily: textTheme.labelLarge?.fontFamily,
            color: AppColors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
      child: child,
    );
  }
}

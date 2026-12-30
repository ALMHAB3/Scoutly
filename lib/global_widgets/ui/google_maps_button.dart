import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/utils/google_maps_links.dart';
import '../../l10n/app_localizations.dart';
import '../app_snackbar.dart';
import 'app_button.dart';
import 'ui_colors.dart';

/// Opens a link of google_maps_links.dart outside the app, and says so when
/// nothing on the device can open it.
Future<void> openGoogleMaps(BuildContext context, Uri link) async {
  final opened = await launchUrl(link, mode: LaunchMode.externalApplication)
      .catchError((_) => false);
  if (!opened && context.mounted) {
    AppSnackbar.error(
        context, AppLocalizations.of(context).offerNavigationFailed);
  }
}

/// Shows one place in Google Maps.
class GoogleMapsButton extends StatelessWidget {
  const GoogleMapsButton({super.key, required this.place});

  final MapPoint place;

  @override
  Widget build(BuildContext context) => AppButton.icon(
        onPressed: () => openGoogleMaps(context, googleMapsPlace(place)),
        variant: AppButtonVariant.secondary,
        height: 48,
        icon: const Icon(Icons.near_me_rounded),
        label: Text(AppLocalizations.of(context).showOnGoogleMaps),
      );
}

/// What a tap on a pin opens: the name of the place and the way to
/// Google Maps.
Future<void> showMapPointSheet(
  BuildContext context, {
  required String name,
  required MapPoint place,
}) =>
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.place_rounded, color: context.uiPrimary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: context.uiInk,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GoogleMapsButton(place: place),
            ],
          ),
        ),
      ),
    );

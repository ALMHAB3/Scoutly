import 'package:flutter/material.dart';

import '../../../../core/services/current_location_service.dart';
import '../../../../core/services/location_settings_service.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// Why the phone does not tell where the customer is, in words.
String locationErrorText(AppLocalizations l10n, CurrentLocationError error) =>
    switch (error) {
      CurrentLocationError.serviceDisabled =>
        l10n.nearbyLocationServiceDisabled,
      CurrentLocationError.permissionDenied =>
        l10n.nearbyLocationPermissionDenied,
      CurrentLocationError.permissionDeniedForever =>
        l10n.nearbyLocationPermissionDeniedForever,
      CurrentLocationError.unableToDetermine =>
        l10n.nearbyLocationUnableToDetermine,
    };

/// Some or all places could not be read. [compact] sits above the ones that
/// could.
class NearbyPlacesError extends StatelessWidget {
  final VoidCallback onRetry;
  final bool compact;

  const NearbyPlacesError({
    super.key,
    required this.onRetry,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, color: context.uiMuted, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(l10n.genericError,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.uiMuted, fontSize: 12)),
            ),
            AppButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(l10n.retry),
              variant: AppButtonVariant.text,
            ),
          ],
        ),
      );
    }
    return AppEmptyState(
      icon: Icons.cloud_off_rounded,
      title: l10n.genericError,
      isError: true,
      actions: [
        AppButton.icon(
          expand: false,
          onPressed: onRetry,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(l10n.retry),
        ),
      ],
    );
  }
}

/// The position is not known, and the button that opens the settings.
class NearbyLocationProblem extends StatelessWidget {
  final CurrentLocationError error;
  final bool compact;
  const NearbyLocationProblem(
      {super.key, required this.error, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(
          children: [
            Icon(Icons.location_off_rounded, color: context.uiDanger, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(locationErrorText(l10n, error),
                  style: TextStyle(color: context.uiMuted, fontSize: 12)),
            ),
            AppButton(
              onPressed: LocationSettingsService.isSupported
                  ? LocationSettingsService.openLocationSettings
                  : null,
              child: Text(l10n.openSettings),
              variant: AppButtonVariant.text,
            ),
          ],
        ),
      );
    }
    return AppEmptyState(
      icon: Icons.location_off_rounded,
      title: l10n.locationPermissionTitle,
      body: locationErrorText(l10n, error),
      isError: true,
      actions: [
        AppButton.icon(
          expand: false,
          onPressed: LocationSettingsService.isSupported
              ? LocationSettingsService.openLocationSettings
              : null,
          icon: const Icon(Icons.settings_outlined),
          label: Text(l10n.openSettings),
        ),
      ],
    );
  }
}

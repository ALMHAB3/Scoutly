import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/partner_listing_form_view_model.dart';
import '../car_pickup_point_picker.dart';
import 'listing_labels.dart';

/// Where the car is: the partner's current location (when at the car) or a
/// point tapped on the map.
class CarPickupPointField extends StatelessWidget {
  const CarPickupPointField({super.key, required this.form});

  final PartnerListingFormViewModel form;

  void _show(FormFieldState<String> field) {
    field.didChange(form.text(ListingField.location));
    // Clear the "set the pickup point" error shown after a failed save.
    if (field.hasError) field.validate();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return FormField<String>(
      initialValue: form.text(ListingField.location),
      validator: (_) => form.fieldProblem(ListingField.location) == null
          ? null
          : carText(l10n, 'pin_not_set'),
      builder: (field) {
        final pin = form.pin;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                carText(l10n, 'pickup_pin'),
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color:
                      isDark ? AppColors.darkSurfaceSecondary : context.uiField,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: field.hasError
                        ? Theme.of(context).colorScheme.error
                        : (isDark ? AppColors.darkBorder : context.uiBorder),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      pin == null
                          ? Icons.location_off_outlined
                          : Icons.location_on_rounded,
                      color: pin == null ? context.uiMuted : context.uiDanger,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        pin == null
                            ? carText(l10n, 'pickup_pin_hint')
                            : '${pin.latitude.toStringAsFixed(6)}, ${pin.longitude.toStringAsFixed(6)}',
                        key: const ValueKey('partner-car-pin'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: pin == null ? null : FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AppButton.icon(
                      key: const ValueKey('partner-car-pin-here'),
                      onPressed: form.isSaving
                          ? null
                          : () async {
                              await form.locate();
                              if (context.mounted) _show(field);
                            },
                      icon: const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(carText(l10n, 'use_location')),
                      variant: AppButtonVariant.secondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppButton.icon(
                      key: const ValueKey('partner-car-pin-map'),
                      onPressed: form.isSaving
                          ? null
                          : () async {
                              final chosen = await CarPickupPointPicker.open(
                                context,
                                initial: form.mapStart,
                                hasInitialPin: pin != null,
                              );
                              if (chosen == null || !context.mounted) return;
                              form.pin = chosen;
                              _show(field);
                            },
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: Text(carText(l10n, 'choose_on_map')),
                      variant: AppButtonVariant.secondary,
                    ),
                  ),
                ],
              ),
              if (field.hasError)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
                  child: Text(
                    field.errorText!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

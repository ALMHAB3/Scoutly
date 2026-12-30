import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/currency_amount_text.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/partner_dashboard_model.dart';
import '../../view_models/listing_attributes.dart';
import 'partner_panel.dart';

class PartnerListingCard extends StatelessWidget {
  const PartnerListingCard({
    super.key,
    required this.listing,
    required this.onEdit,
    required this.onToggle,
  });

  final PartnerListing listing;
  final VoidCallback onEdit;

  /// Pauses it, or makes it active again.
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String? textOf(Object? value) =>
        attributeText(value, yes: l10n.commonYes, no: l10n.commonNo);
    final status =
        listing.active ? l10n.partnerStatusActive : l10n.partnerStatusPaused;
    final availableRooms = listing.availableRooms;
    final location = [listing.locationName, listing.country]
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty && value.toLowerCase() != 'null')
        .join(', ');
    final dynamicDetails =
        listingDetails(listing, yes: l10n.commonYes, no: l10n.commonNo);
    final carSpecs =
        listing.type == 'car' ? _carSpecs(l10n, textOf) : const <Widget>[];
    final features = attributeList(listing.attributes['features'],
        yes: l10n.commonYes, no: l10n.commonNo);
    return PartnerPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (listing.type == 'hotel' &&
              listing.imageUrl.trim().isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: AppNetworkImage(
                url: listing.imageUrl,
                fallbackIcon: Icons.hotel_rounded,
                height: 110,
                width: double.infinity,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: Text(listing.title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                    color: listing.active
                        ? AppColors.accentGreen.withValues(alpha: .12)
                        : AppColors.accentOrange.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(status,
                    style: TextStyle(
                        color: listing.active
                            ? context.uiSuccess
                            : context.uiWarning,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (location.isNotEmpty)
            Text(location,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          if (listing.listingCode != null) ...[
            const SizedBox(height: 4),
            Text(
              '${l10n.partnerGeneratedCode}: ${listing.listingCode}'
              '${listing.type == 'flight' ? ' · ${listing.attributes['flight_number'] ?? ''}' : ''}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 4),
          CurrencyAmountText(
            amount: listing.price,
            decimalDigits: 2,
            prefix: listing.type == 'hotel'
                ? '${l10n.hotelNightPrice} · '
                : '${_typeLabel(l10n)} · ',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (listing.type == 'hotel') ...[
            if (listing.locationName.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '${l10n.partnerHotelLocationName}: ${listing.locationName}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
            if (listing.amenities.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: listing.amenities.take(5).map((amenity) {
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      amenity,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  );
                }).toList(),
              ),
            ],
            if (listing.nonEmptyAttributes.containsKey('available_rooms')) ...[
              const SizedBox(height: 8),
              Text(
                '${l10n.partnerHotelAvailableRooms}: $availableRooms',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
            if (textOf(listing.attributes['location_input']) != null) ...[
              const SizedBox(height: 4),
              Text(
                '${l10n.partnerHotelLocation}: ${textOf(listing.attributes['location_input'])}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ],
          if (listing.type == 'car') ...[
            if (carSpecs.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: carSpecs,
              ),
            ],
            if (features.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: features
                    .map((feature) => Chip(
                          avatar:
                              const Icon(Icons.check_circle_outline, size: 16),
                          label: Text(feature),
                          visualDensity: VisualDensity.compact,
                        ))
                    .toList(),
              ),
            ],
            if (textOf(listing.attributes['available_vehicles']) != null) ...[
              const SizedBox(height: 4),
              Text(
                '${l10n.partnerAvailableVehicles}: ${textOf(listing.attributes['available_vehicles'])}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ],
          if (dynamicDetails.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: dynamicDetails
                  .map((detail) => _detailChip(context, detail.$1, detail.$2))
                  .toList(growable: false),
            ),
          ],
          if (listing.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(listing.description,
                maxLines: 2, overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              AppButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(l10n.partnerEditListing),
                variant: AppButtonVariant.text,
              ),
              AppButton(
                onPressed: onToggle,
                child: Text(listing.active
                    ? l10n.partnerStatusPaused
                    : l10n.partnerStatusActive),
                variant: AppButtonVariant.secondary,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _detailChip(BuildContext context, String label, String value) =>
      Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          '$label: $value',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          softWrap: true,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );

  List<Widget> _carSpecs(
      AppLocalizations l10n, String? Function(Object? value) textOf) {
    final values = listing.nonEmptyAttributes;
    final specs = <Widget>[];
    String? value(String key) => textOf(values[key]);

    if (value('rating') case final rating?) {
      specs.add(_specChip(Icons.star_rounded, rating));
    }
    if (value('fuel_type') case final fuelType?) {
      specs.add(_specChip(Icons.local_gas_station_rounded, fuelType));
    }
    if (value('transmission') case final transmission?) {
      specs.add(_specChip(Icons.settings_rounded, transmission));
    }
    if (values.containsKey('has_ac')) {
      final hasAc = values['has_ac'] == true ||
          values['has_ac'] == 1 ||
          '${values['has_ac']}'.toLowerCase() == 'true';
      specs.add(_specChip(
          Icons.ac_unit_rounded, hasAc ? l10n.carHasAc : l10n.carNoAc));
    }
    if (value('luggage_capacity') case final luggage?) {
      specs.add(_specChip(
          Icons.luggage_rounded, '$luggage ${l10n.partnerMaxLuggage}'));
    }
    if (value('seats') case final seats?) {
      specs.add(_specChip(Icons.people_rounded, '$seats ${l10n.partnerSeats}'));
    }
    return specs;
  }

  Widget _specChip(IconData icon, String label) => Chip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        visualDensity: VisualDensity.compact,
      );

  String _typeLabel(AppLocalizations l10n) => switch (listing.type) {
        'flight' => l10n.partnerTypeFlight,
        'hotel' => l10n.partnerTypeHotel,
        'car' => l10n.partnerTypeCar,
        'transfer' => l10n.partnerTypeTransfer,
        'package' => l10n.partnerTypePackage,
        _ => l10n.partnerServiceType,
      };
}

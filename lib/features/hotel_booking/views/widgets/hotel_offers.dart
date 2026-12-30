import 'package:flutter/material.dart';

import '../../../../core/utils/price_format.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/hotel_model.dart';
import '../hotel_labels.dart';

/// The room rates of a hotel.
class HotelOffers extends StatelessWidget {
  const HotelOffers({super.key, required this.hotel});

  final HotelModel hotel;

  String _name(Map<String, dynamic> offer, String fallback) {
    final roomName = offer['room_name']?.toString().trim() ?? '';
    final rateName = offer['name']?.toString().trim() ?? '';
    final label =
        [roomName, rateName].where((value) => value.isNotEmpty).join(' · ');
    return label.isEmpty ? fallback : label;
  }

  /// Offer total in the user's currency (converted from the offer's).
  String _price(BuildContext context, Map<String, dynamic> offer) {
    final amount = double.tryParse(
      '${offer['total_amount'] ?? offer['stay_total'] ?? ''}',
    );
    if (amount == null || !amount.isFinite) return '—';
    final currency = (offer['total_currency'] ??
            offer['price_currency'] ??
            offer['currency'] ??
            hotel.priceCurrencyCode)
        .toString()
        .toUpperCase();
    return formatPrice(context, amount, from: currency);
  }

  @override
  Widget build(BuildContext context) {
    final labels = HotelLabels(AppLocalizations.of(context));
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: [
          for (var i = 0; i < hotel.offers.length; i++) ...[
            if (i > 0) Divider(height: 1, color: context.uiBorder),
            _OfferRow(
              name: _name(hotel.offers[i], labels.roomRates),
              price: _price(context, hotel.offers[i]),
            ),
          ],
        ],
      ),
    );
  }
}

class _OfferRow extends StatelessWidget {
  final String name;
  final String price;
  const _OfferRow({required this.name, required this.price});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(Icons.bed_rounded, size: 18, color: context.uiPrimary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.uiInk,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              price,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: context.uiPrimary,
              ),
            ),
          ],
        ),
      );
}

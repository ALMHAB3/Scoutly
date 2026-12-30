import 'flight_model.dart';

/// A Scoutly AI travel package: only the services the traveler asked for
/// (flight, hotel, car, Libyan visa assistance request). Prices and the
/// total come from the server; the app never computes them.
class TravelPackageItem {
  final String type; // flight | hotel | car | visa
  final String? ref;
  final String summary;
  final double? price;
  final Map<String, dynamic> details;

  const TravelPackageItem({
    required this.type,
    this.ref,
    required this.summary,
    this.price,
    this.details = const {},
  });

  bool get isFlight => type == 'flight';
  bool get isVisa => type == 'visa';

  /// The number of the partner's offer.
  String get listingId => '${details['listing_id']}';

  /// How many travelers a flight is for.
  int get passengers => (details['passengers'] as num?)?.toInt() ?? 1;

  /// The flight, for its tickets.
  FlightModel toFlight() {
    String text(String key) => '${details[key] ?? ''}';
    final start =
        DateTime.tryParse(text('departure_time')) ?? DateTime.now();
    final end = DateTime.tryParse(text('arrival_time')) ?? start;
    return FlightModel(
      id: 'partner-$listingId',
      airline: text('airline'),
      airlineCode: '',
      flightNumber: text('flight_number'),
      originCode: text('origin_code'),
      originCity: text('origin_city'),
      destinationCode: text('destination_code'),
      destinationCity: text('destination_city'),
      departureTime: start,
      arrivalTime: end,
      durationMinutes: end.difference(start).inMinutes,
      isDirect: true,
      stops: 0,
      economyPrice: price ?? 0,
      seatsAvailable: 0,
    );
  }

  factory TravelPackageItem.fromJson(Map<String, dynamic> json) =>
      TravelPackageItem(
        type: json['type']?.toString() ?? '',
        ref: json['ref']?.toString(),
        summary: json['summary']?.toString() ?? '',
        price: json['price'] is num
            ? (json['price'] as num).toDouble()
            : double.tryParse('${json['price'] ?? ''}'),
        details: json['details'] is Map
            ? Map<String, dynamic>.from(json['details'] as Map)
            : const {},
      );

  Map<String, dynamic> toJson() => {
        'type': type,
        if (ref != null) 'ref': ref,
        'summary': summary,
        'price': price,
        'details': details,
      };
}

class TravelPackageProposal {
  final String packageId;
  final String currency;
  final List<TravelPackageItem> items;
  final double total;
  final int travelers;
  final DateTime? expiresAt;

  const TravelPackageProposal({
    required this.packageId,
    required this.currency,
    required this.items,
    required this.total,
    required this.travelers,
    this.expiresAt,
  });

  bool isExpired([DateTime? now]) =>
      expiresAt != null && !(now ?? DateTime.now()).isBefore(expiresAt!);

  List<TravelPackageItem> get flights =>
      items.where((item) => item.isFlight).toList();

  TravelPackageItem? itemOfType(String type) {
    for (final item in items) {
      if (item.type == type) return item;
    }
    return null;
  }

  /// Null when the payload is not a usable package.
  static TravelPackageProposal? tryParse(Object? json) {
    if (json is! Map) return null;
    final map = Map<String, dynamic>.from(json);
    final items = (map['items'] is List ? map['items'] as List : const [])
        .whereType<Map>()
        .map((item) => TravelPackageItem.fromJson(Map<String, dynamic>.from(item)))
        .where((item) => const {'flight', 'hotel', 'car', 'visa'}.contains(item.type))
        .toList();
    final id = map['package_id']?.toString() ?? '';
    if (id.isEmpty || items.isEmpty) return null;
    final total = map['total'] is num
        ? (map['total'] as num).toDouble()
        : double.tryParse('${map['total'] ?? ''}');
    if (total == null) return null;
    return TravelPackageProposal(
      packageId: id,
      currency: map['currency']?.toString() ?? 'USD',
      items: items,
      total: total,
      travelers: (map['travelers'] as num?)?.toInt() ?? 1,
      expiresAt: DateTime.tryParse(map['expires_at']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toJson() => {
        'package_id': packageId,
        'currency': currency,
        'items': items.map((item) => item.toJson()).toList(),
        'total': total,
        'travelers': travelers,
        if (expiresAt != null) 'expires_at': expiresAt!.toUtc().toIso8601String(),
      };
}

/// Answer of POST /packages/quote or /packages/confirm: success, or a 409
/// explaining that prices changed or an item is no longer available.
class PackageOutcome {
  final int status;
  final Map<String, dynamic> body;

  const PackageOutcome(this.status, this.body);

  bool get ok => status >= 200 && status < 300;
  bool get priceChanged =>
      status == 409 && body['message'] == 'PACKAGE_PRICE_CHANGED';
  bool get itemUnavailable =>
      status == 409 && body['message'] == 'PACKAGE_ITEM_UNAVAILABLE';

  double? get total => body['total'] is num
      ? (body['total'] as num).toDouble()
      : double.tryParse('${body['total'] ?? ''}');

  /// The package with the live prices from a PACKAGE_PRICE_CHANGED answer.
  TravelPackageProposal withLivePrices(TravelPackageProposal proposal) {
    final changes = (body['items'] is List ? body['items'] as List : const [])
        .whereType<Map>()
        .toList();
    final items = [
      for (final item in proposal.items)
        () {
          for (final change in changes) {
            final sameItem = change['type'] == item.type &&
                (item.ref == null || change['ref']?.toString() == item.ref);
            if (sameItem) {
              final price = change['price'];
              return TravelPackageItem(
                type: item.type,
                ref: item.ref,
                summary: item.summary,
                price: price is num ? price.toDouble() : double.tryParse('$price'),
                details: item.details,
              );
            }
          }
          return item;
        }(),
    ];
    return TravelPackageProposal(
      packageId: proposal.packageId,
      currency: proposal.currency,
      items: items,
      total: total ?? proposal.total,
      travelers: proposal.travelers,
      expiresAt: proposal.expiresAt,
    );
  }
}

class OfferBookingRequest {
  final String id;
  final String reference;
  final String offerId;
  final String offerTitle;
  final String offerTitleAr;
  final String offerLocation;
  final String imageUrl;
  final double estimatedPriceUsd;
  final DateTime? preferredTravelDate;
  final int travelers;
  final String customerNote;
  final String status;
  final double? confirmedPriceUsd;
  final String adminNote;
  final DateTime? createdAt;
  final String customerName;
  final String customerEmail;
  final String customerPhone;

  const OfferBookingRequest({
    required this.id,
    required this.reference,
    required this.offerId,
    required this.offerTitle,
    required this.offerTitleAr,
    required this.offerLocation,
    required this.imageUrl,
    required this.estimatedPriceUsd,
    required this.preferredTravelDate,
    required this.travelers,
    required this.customerNote,
    required this.status,
    required this.confirmedPriceUsd,
    required this.adminNote,
    required this.createdAt,
    this.customerName = '',
    this.customerEmail = '',
    this.customerPhone = '',
  });

  String displayTitle(String languageCode) =>
      languageCode.toLowerCase().startsWith('ar') &&
              offerTitleAr.trim().isNotEmpty
          ? offerTitleAr
          : offerTitle;

  factory OfferBookingRequest.fromJson(Map<String, dynamic> json) =>
      OfferBookingRequest(
        id: '${json['id'] ?? ''}',
        reference: '${json['reference'] ?? ''}',
        offerId: '${json['offer_id'] ?? ''}',
        offerTitle: '${json['offer_title'] ?? ''}',
        offerTitleAr: '${json['offer_title_ar'] ?? ''}',
        offerLocation: '${json['offer_location'] ?? ''}',
        imageUrl: '${json['offer_image_url'] ?? ''}',
        estimatedPriceUsd: _number(json['estimated_price_usd']),
        preferredTravelDate:
            DateTime.tryParse('${json['preferred_travel_date'] ?? ''}'),
        travelers: _number(json['travelers']).toInt(),
        customerNote: '${json['customer_note'] ?? ''}',
        status: '${json['status'] ?? 'pending'}',
        confirmedPriceUsd: json['confirmed_price_usd'] == null
            ? null
            : _number(json['confirmed_price_usd']),
        adminNote: '${json['admin_note'] ?? ''}',
        createdAt: DateTime.tryParse('${json['created_at'] ?? ''}'),
        customerName: '${json['customer_name'] ?? ''}',
        customerEmail: '${json['customer_email'] ?? ''}',
        customerPhone: '${json['customer_phone'] ?? ''}',
      );

  static double _number(Object? value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
}

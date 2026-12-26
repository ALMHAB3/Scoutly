import '../core/utils/json_values.dart';

/// نوع الحجز — الطيران بيستخدم TripModel المخصص له (شكله مختلف تمامًا:
/// مطارات، رقم رحلة..الخ)، والموديل ده بيغطي الباقي (فندق/سيارة/نشاط)
/// اللي بينفعهم شكل عام موحّد.
/// `visa` is a Libyan visa assistance request from a Scoutly AI package.
enum BookingType { hotel, car, attraction, package, visa }

class BookingModel {
  final String id;
  final BookingType type;
  final String title; // اسم الفندق / السيارة / النشاط
  final String subtitle; // المدينة أو الموقع
  final DateTime date; // تاريخ الوصول / الاستلام / الزيارة
  final DateTime? endDate;
  final double? price;
  final String? refCode;
  final String status; // 'upcoming' | 'completed' | 'cancelled'
  final String? imageUrl; // صورة الغلاف في كارت رحلاتي
  final int? partnerListingId;
  final int rooms;

  /// What the customer was charged, in the currency they paid in (e.g. LYD).
  /// My Trips shows this instead of [price] (USD) when present.
  final String? bookingCurrencyCode;
  final double? bookingDisplayAmount;

  const BookingModel({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.date,
    this.endDate,
    this.price,
    this.refCode,
    this.status = 'upcoming',
    this.imageUrl,
    this.partnerListingId,
    this.rooms = 1,
    this.bookingCurrencyCode,
    this.bookingDisplayAmount,
  });

  /// Amount and currency to show for this booking.
  double? get paidAmount => bookingDisplayAmount ?? price;
  String get paidCurrencyCode =>
      bookingDisplayAmount != null && bookingCurrencyCode != null
          ? bookingCurrencyCode!
          : 'USD';

  factory BookingModel.fromJson(Map<String, dynamic> json) => BookingModel(
        id: stringFromDynamic(json['id']),
        type: BookingType.values.firstWhere(
          (t) => t.name == stringFromDynamic(json['type']),
          orElse: () => BookingType.hotel,
        ),
        title: stringFromDynamic(json['title']),
        subtitle: stringFromDynamic(json['subtitle']),
        date: DateTime.tryParse(stringFromDynamic(json['date'])) ??
            DateTime.now(),
        endDate: json['end_date'] == null ||
                stringFromDynamic(json['end_date']).isEmpty
            ? null
            : DateTime.tryParse(stringFromDynamic(json['end_date'])),
        price: json['price'] == null ? null : doubleFromDynamic(json['price']),
        refCode: json['ref_code'] == null
            ? null
            : stringFromDynamic(json['ref_code']),
        status: stringFromDynamic(json['status'], 'upcoming'),
        imageUrl: json['image_url'] == null ||
                stringFromDynamic(json['image_url']).isEmpty
            ? null
            : stringFromDynamic(json['image_url']),
        partnerListingId: json['partner_listing_id'] == null
            ? null
            : int.tryParse(json['partner_listing_id'].toString()),
        rooms: int.tryParse('${json['rooms'] ?? 1}') ?? 1,
        bookingCurrencyCode: json['booking_currency'] == null
            ? null
            : stringFromDynamic(json['booking_currency']).toUpperCase(),
        bookingDisplayAmount: json['booking_display_amount'] == null
            ? null
            : doubleFromDynamic(json['booking_display_amount']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'title': title,
        'subtitle': subtitle,
        'date': date.toUtc().toIso8601String(),
        'end_date': endDate?.toUtc().toIso8601String(),
        'price': price,
        'ref_code': refCode,
        'status': status,
        'image_url': imageUrl,
        'partner_listing_id': partnerListingId,
        if (type == BookingType.hotel) 'rooms': rooms,
        if (bookingCurrencyCode != null && bookingDisplayAmount != null) ...{
          'booking_currency': bookingCurrencyCode,
          'booking_display_amount': bookingDisplayAmount,
        },
      };
}

/// Where a customer's request stands with the administrator.
enum RequestStatus { pending, approved, rejected }

/// What passport and trip requests have in common.
abstract class CustomerRequest {
  final int id;
  final RequestStatus status;

  /// Why it was rejected.
  final String reviewNote;

  /// Only the admin lists have the customer.
  final String customerName;
  final String customerEmail;
  final String customerPhone;

  CustomerRequest(Map<String, dynamic> json)
      : id = (json['id'] as num).toInt(),
        status = RequestStatus.values.asNameMap()[json['status']] ??
            RequestStatus.pending,
        reviewNote = _text(json, 'review_note'),
        customerName = _text(json, 'customer_name'),
        customerEmail = _text(json, 'customer_email'),
        customerPhone = _text(json, 'customer_phone');

  bool get isPending => status == RequestStatus.pending;

  /// Only trips are paid for.
  bool get isPaid => false;

  static String _text(Map<String, dynamic> json, String key) =>
      (json[key] ?? '').toString();
}

/// A passport a customer adds to their account.
class PassportRequest extends CustomerRequest {
  final String fullName;
  final String nationality;
  final String passportNumber;
  final DateTime? dateOfBirth;
  final DateTime? passportExpiry;
  final bool hasPhoto;

  PassportRequest.fromJson(super.json)
      : fullName = CustomerRequest._text(json, 'full_name'),
        nationality = CustomerRequest._text(json, 'nationality'),
        passportNumber = CustomerRequest._text(json, 'passport_number'),
        dateOfBirth =
            DateTime.tryParse(CustomerRequest._text(json, 'date_of_birth')),
        passportExpiry =
            DateTime.tryParse(CustomerRequest._text(json, 'passport_expiry')),
        hasPhoto = json['has_photo'] == true;
}

/// A ready-made trip a customer asks for, with or without a passport.
class TripRequest extends CustomerRequest {
  final String offerTitle;
  final String offerTitleAr;
  final double pricePerPerson;
  final int durationNights;
  final DateTime? startDate;
  final int travelers;
  final String phone;
  final String note;

  /// The customer's last passport request: none, pending, approved, rejected.
  final String passportStatus;

  /// The server takes a payment for it now.
  final bool payable;
  final DateTime? paidAt;

  /// What the customer was charged, in [paidCurrency].
  final double paidAmount;
  final String paidCurrency;

  TripRequest.fromJson(super.json)
      : offerTitle = CustomerRequest._text(json, 'offer_title'),
        offerTitleAr = CustomerRequest._text(json, 'offer_title_ar'),
        pricePerPerson =
            double.tryParse('${json['price_per_person'] ?? ''}') ?? 0,
        durationNights = (json['duration_nights'] as num?)?.toInt() ?? 0,
        startDate =
            DateTime.tryParse(CustomerRequest._text(json, 'start_date')),
        travelers = (json['travelers'] as num?)?.toInt() ?? 1,
        phone = CustomerRequest._text(json, 'phone'),
        note = CustomerRequest._text(json, 'note'),
        passportStatus = CustomerRequest._text(json, 'passport_status'),
        payable = json['payable'] == true,
        paidAt = DateTime.tryParse(CustomerRequest._text(json, 'paid_at')),
        paidAmount = double.tryParse('${json['paid_amount'] ?? ''}') ?? 0,
        paidCurrency = CustomerRequest._text(json, 'paid_currency').trim();

  @override
  bool get isPaid => paidAt != null;

  double get total => pricePerPerson * travelers;

  String displayTitle(String languageCode) =>
      languageCode == 'ar' && offerTitleAr.isNotEmpty
          ? offerTitleAr
          : offerTitle;
}

/// A Libyan visa application and, once approved, the issued visa and the
/// prepaid SIM (calls + internet) activation code.
class VisaApplication {
  final int id;
  final String reference;
  final String fullName;
  final String nationality;
  final String? residence;
  final String passportNumber;
  final DateTime? dateOfBirth;
  final DateTime? passportExpiry;
  final String email;
  final String phone;
  final DateTime? arrivalDate;
  final int stayDays;
  final String? purpose;
  final String? visaType;
  final String? referralReference;
  final String status;
  final String? ministryReference;
  final DateTime? submittedToMinistryAt;
  final String? visaNumber;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final String? approvalDocumentUrl;
  final String? approvalDocumentName;
  final String? simActivationCode;
  final String? simPlan;
  final String? reviewNote;
  final DateTime? createdAt;

  const VisaApplication({
    required this.id,
    required this.reference,
    required this.fullName,
    required this.nationality,
    this.residence,
    required this.passportNumber,
    this.dateOfBirth,
    this.passportExpiry,
    this.email = '',
    this.phone = '',
    this.arrivalDate,
    required this.stayDays,
    this.purpose,
    this.visaType,
    this.referralReference,
    required this.status,
    this.ministryReference,
    this.submittedToMinistryAt,
    this.visaNumber,
    this.validFrom,
    this.validUntil,
    this.approvalDocumentUrl,
    this.approvalDocumentName,
    this.simActivationCode,
    this.simPlan,
    this.reviewNote,
    this.createdAt,
  });

  bool get isPending => status == 'pending';
  bool get isSubmittedToMinistry => status == 'submitted_to_ministry';
  bool get isUnderReview => isPending || isSubmittedToMinistry;
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';

  static DateTime? _date(dynamic value) {
    final text = value?.toString() ?? '';
    return text.isEmpty ? null : DateTime.tryParse(text);
  }

  static String? _text(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  factory VisaApplication.fromJson(Map<String, dynamic> json) =>
      VisaApplication(
        id: (json['id'] as num?)?.toInt() ?? 0,
        reference: json['reference']?.toString() ?? '',
        fullName: json['full_name']?.toString() ?? '',
        nationality: json['nationality']?.toString() ?? '',
      residence: json['residence']?.toString(),
        passportNumber: json['passport_number']?.toString() ?? '',
        dateOfBirth: _date(json['date_of_birth']),
        passportExpiry: _date(json['passport_expiry']),
        email: json['email']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        arrivalDate: _date(json['arrival_date']),
        stayDays: (json['stay_days'] as num?)?.toInt() ?? 0,
        purpose: json['purpose']?.toString(),
        visaType: json['visa_type']?.toString(),
        referralReference: json['referral_reference']?.toString(),
        status: json['status']?.toString() ?? 'pending',
        ministryReference: _text(json['ministry_reference']),
        submittedToMinistryAt: _date(json['submitted_to_ministry_at']),
        visaNumber: _text(json['visa_number']),
        validFrom: _date(json['valid_from']),
        validUntil: _date(json['valid_until']),
        approvalDocumentUrl: _text(json['approval_document_url']),
        approvalDocumentName: _text(json['approval_document_name']),
        simActivationCode: _text(json['esim_activation_code']),
        simPlan: _text(json['esim_plan']),
        reviewNote: _text(json['review_note']),
        createdAt: _date(json['created_at']),
      );
}

/// What the traveler submits; dates are sent as YYYY-MM-DD.
class VisaApplicationRequest {
  final String fullName;
  final String nationality;
  final String? residence;
  final DateTime dateOfBirth;
  final String passportNumber;
  final DateTime passportExpiry;
  final String email;
  final String phone;
  final DateTime arrivalDate;
  final int stayDays;
  final String? purpose;
  final String? visaType;
  final String? referralReference;

  const VisaApplicationRequest({
    required this.fullName,
    required this.nationality,
    this.residence,
    required this.dateOfBirth,
    required this.passportNumber,
    required this.passportExpiry,
    required this.email,
    required this.phone,
    required this.arrivalDate,
    required this.stayDays,
    this.purpose,
    this.visaType,
    this.referralReference,
  });

  static String _day(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
        'full_name': fullName.trim(),
        'nationality': nationality.trim(),
        'residence': residence?.trim(),
        'date_of_birth': _day(dateOfBirth),
        'passport_number': passportNumber.trim().toUpperCase(),
        'passport_expiry': _day(passportExpiry),
        'email': email.trim(),
        'phone': phone.trim(),
        'arrival_date': _day(arrivalDate),
        'stay_days': stayDays,
        'purpose': purpose,
      'visa_type': visaType,
      'referral_reference': referralReference,
      };
}

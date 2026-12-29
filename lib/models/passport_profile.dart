class PassportProfile {
  final String fullName;
  final String dateOfBirth;
  final String gender;
  final String nationality;
  final String passportNumber;
  final String issuingCountry;
  final String passportExpiry;
  final bool hasImage;

  const PassportProfile({
    required this.fullName,
    required this.dateOfBirth,
    required this.gender,
    required this.nationality,
    required this.passportNumber,
    required this.issuingCountry,
    required this.passportExpiry,
    required this.hasImage,
  });

  const PassportProfile.empty()
      : fullName = '',
        dateOfBirth = '',
        gender = '',
        nationality = '',
        passportNumber = '',
        issuingCountry = '',
        passportExpiry = '',
        hasImage = false;

  factory PassportProfile.fromJson(Map<String, dynamic> json) {
    return PassportProfile(
      fullName: json['full_name']?.toString() ?? '',
      dateOfBirth: json['date_of_birth']?.toString() ?? '',
      gender: json['gender']?.toString() ?? '',
      nationality: json['nationality']?.toString() ?? '',
      passportNumber: json['passport_number']?.toString() ?? '',
      issuingCountry: json['passport_issuing_country']?.toString() ?? '',
      passportExpiry: json['passport_expiry']?.toString() ?? '',
      hasImage: json['has_image'] == true,
    );
  }
}

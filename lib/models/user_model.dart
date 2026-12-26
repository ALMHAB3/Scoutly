import '../core/utils/json_values.dart';

class UserModel {
  final int id;
  final String name;
  final String email;

  /// Chosen by the user; null until then.
  final String? username;
  final String phone;
  final String role;
  final int? partnerId;
  final String? partnerName;
  final String? partnerServiceType;
  final String? photoUrl;
  final String? token;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    this.username,
    required this.phone,
    this.role = 'customer',
    this.partnerId,
    this.partnerName,
    this.partnerServiceType,
    this.photoUrl,
    this.token,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: intFromDynamic(json['id']),
        name: stringFromDynamic(json['name']),
        email: stringFromDynamic(json['email']),
        username: json['username']?.toString(),
        phone: stringFromDynamic(json['phone']),
        role: stringFromDynamic(json['role'], 'customer'),
        partnerId: json['partner_id'] == null
            ? null
            : intFromDynamic(json['partner_id']),
        partnerName: json['partner_name']?.toString(),
        partnerServiceType: json['partner_service_type']?.toString(),
        photoUrl: json['photo_url'] == null
            ? null
            : stringFromDynamic(json['photo_url']),
        token: json['token'] == null ? null : stringFromDynamic(json['token']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'username': username,
        'phone': phone,
        'role': role,
        'partner_id': partnerId,
        'partner_name': partnerName,
        'partner_service_type': partnerServiceType,
        'photo_url': photoUrl,
      };

  UserModel copyWith(
          {String? name, String? phone, String? photoUrl, String? username}) =>
      UserModel(
        id: id,
        name: name ?? this.name,
        email: email,
        username: username ?? this.username,
        phone: phone ?? this.phone,
        role: role,
        partnerId: partnerId,
        partnerName: partnerName,
        partnerServiceType: partnerServiceType,
        photoUrl: photoUrl ?? this.photoUrl,
        token: token,
      );

  bool get isAdmin => role.toLowerCase() == 'admin';
  bool get isPartner => role.toLowerCase() == 'partner' && partnerId != null;
}

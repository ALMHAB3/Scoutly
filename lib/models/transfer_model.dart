import '../core/utils/json_values.dart';

class TransferModel {
  final String id;
  final String vehicleType; // 'sedan' | 'minivan' | 'bus' | 'luxury'
  final String vehicleName;
  final int? maxPassengers;
  final String? city;
  final int maxLuggage;
  final double price;
  final String pickupLocation;
  final String dropoffLocation;
  final DateTime? pickupTime;
  DateTime get pickupTimeOrNow => pickupTime ?? DateTime.now();
  final int durationMinutes;
  final String? driverName;
  final String? driverPhone;
  final double? driverRating;
  final String? vehicleImageUrl;
  final String? photoCredit;
  final String? photoLicence;
  final String? photoLicenceUrl;
  final String status; // 'pending' | 'confirmed' | 'completed'
  final String providerName;
  final List<String> includedServices;
  final int? partnerListingId;
  final String? partnerName;

  /// Set by the taxi partner once a driver is assigned; null until then.
  final String? driverPhotoUrl;
  final String? vehiclePlate;
  final String? vehicleColor;

  /// The points the customer picked on the map; null for older rides.
  final double? pickupLat;
  final double? pickupLng;
  final double? dropoffLat;
  final double? dropoffLng;

  bool get hasDriver => (driverName ?? '').trim().isNotEmpty;
  bool get hasRoutePoints =>
      pickupLat != null &&
      pickupLng != null &&
      dropoffLat != null &&
      dropoffLng != null;

  double get priceUSD => price; // alias

  TransferModel copyWith({
    String? pickupLocation,
    String? dropoffLocation,
    String? city,
    DateTime? pickupTime,
    double? pickupLat,
    double? pickupLng,
    double? dropoffLat,
    double? dropoffLng,
  }) =>
      TransferModel(
        id: id,
        vehicleType: vehicleType,
        vehicleName: vehicleName,
        maxPassengers: maxPassengers,
        maxLuggage: maxLuggage,
        price: price,
        pickupLocation: pickupLocation ?? this.pickupLocation,
        dropoffLocation: dropoffLocation ?? this.dropoffLocation,
        city: city ?? this.city,
        pickupTime: pickupTime ?? this.pickupTime,
        durationMinutes: durationMinutes,
        driverName: driverName,
        driverPhone: driverPhone,
        driverRating: driverRating,
        vehicleImageUrl: vehicleImageUrl,
        photoCredit: photoCredit,
        photoLicence: photoLicence,
        photoLicenceUrl: photoLicenceUrl,
        status: status,
        providerName: providerName,
        includedServices: includedServices,
        partnerListingId: partnerListingId,
        partnerName: partnerName,
        driverPhotoUrl: driverPhotoUrl,
        vehiclePlate: vehiclePlate,
        vehicleColor: vehicleColor,
        pickupLat: pickupLat ?? this.pickupLat,
        pickupLng: pickupLng ?? this.pickupLng,
        dropoffLat: dropoffLat ?? this.dropoffLat,
        dropoffLng: dropoffLng ?? this.dropoffLng,
      );

  const TransferModel({
    required this.id,
    required this.vehicleType,
    required this.vehicleName,
    required this.maxPassengers,
    this.city,
    required this.maxLuggage,
    required this.price,
    required this.pickupLocation,
    required this.dropoffLocation,
    required this.pickupTime,
    required this.durationMinutes,
    this.driverName,
    this.driverPhone,
    this.driverRating,
    this.vehicleImageUrl,
    this.photoCredit,
    this.photoLicence,
    this.photoLicenceUrl,
    this.status = 'pending',
    this.providerName = 'Scoutly Transfers',
    this.includedServices = const [],
    this.partnerListingId,
    this.partnerName,
    this.driverPhotoUrl,
    this.vehiclePlate,
    this.vehicleColor,
    this.pickupLat,
    this.pickupLng,
    this.dropoffLat,
    this.dropoffLng,
  });

  static String? _optionalText(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty || text == 'null' ? null : text;
  }

  static double? _optionalDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value is DateTime) return value;
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static String? _credit(Map<String, dynamic> json, String key) {
    final attributes = json['attributes'];
    final value = json[key] ?? (attributes is Map ? attributes[key] : null);
    final text = value?.toString().trim();
    return text == null || text.isEmpty ? null : text;
  }

  factory TransferModel.fromJson(Map<String, dynamic> json) => TransferModel(
        id: stringFromDynamic(json['id']),
        vehicleType: stringFromDynamic(json['vehicle_type']),
        vehicleName: stringFromDynamic(json['vehicle_name']),
        maxPassengers: intFromDynamic(json['max_passengers'], 1),
        maxLuggage: intFromDynamic(json['max_luggage'], 0),
        price: doubleFromDynamic(json['price']),
        pickupLocation: stringFromDynamic(json['pickup_location']),
        dropoffLocation: stringFromDynamic(json['dropoff_location']),
        city: _optionalText(json['city']),
        pickupTime: _parseDateTime(json['pickup_time']),
        durationMinutes: intFromDynamic(json['duration_minutes'], 0),
        driverName: stringFromDynamic(json['driver_name'], 'null') == 'null'
            ? null
            : stringFromDynamic(json['driver_name']),
        driverPhone: stringFromDynamic(json['driver_phone'], 'null') == 'null'
            ? null
            : stringFromDynamic(json['driver_phone']),
        driverRating: json['driver_rating'] == null
            ? null
            : doubleFromDynamic(json['driver_rating']),
        vehicleImageUrl:
            stringFromDynamic(json['vehicle_image_url'], 'null') == 'null'
                ? null
                : stringFromDynamic(json['vehicle_image_url']),
        status: stringFromDynamic(json['status'], 'pending'),
        providerName:
            stringFromDynamic(json['provider_name'], 'Scoutly Transfers'),
        includedServices: (json['included_services'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
        partnerListingId: json['partner_listing_id'] == null
            ? null
            : intFromDynamic(json['partner_listing_id']),
        partnerName: json['partner_name']?.toString(),
        driverPhotoUrl: _optionalText(json['driver_photo_url']),
        vehiclePlate: _optionalText(json['vehicle_plate']),
        vehicleColor: _optionalText(json['vehicle_color']),
        pickupLat: _optionalDouble(json['pickup_lat']),
        pickupLng: _optionalDouble(json['pickup_lng']),
        dropoffLat: _optionalDouble(json['dropoff_lat']),
        dropoffLng: _optionalDouble(json['dropoff_lng']),
        photoCredit: _credit(json, 'photo_credit'),
        photoLicence: _credit(json, 'photo_licence'),
        photoLicenceUrl: _credit(json, 'photo_licence_url'),
      );
}

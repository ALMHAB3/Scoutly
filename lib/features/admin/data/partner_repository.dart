import 'dart:typed_data';

import 'package:dio/dio.dart' show FormData, MultipartFile;

import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/data/airports_repository.dart';
import '../../../core/services/api_result.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/partner_dashboard_model.dart';
import '../../../models/user_model.dart';

/// What a partner company sees and changes of its own.
class PartnerRepository {
  const PartnerRepository();

  static ApiClient get _api => ApiClient.instance;

  static const _listings = '/partner/listings';

  UserModel? get user => Session.instance.user;

  Future<ApiResult<PartnerDashboardData>> dashboard() =>
      _api.request((http) async {
        final answer = await http.get('/partner/dashboard');
        return PartnerDashboardData.fromJson(
            answer.data as Map<String, dynamic>);
      });

  Future<ApiResult<List<PartnerListing>>> listings() =>
      _api.list(_listings, 'listings', PartnerListing.fromJson);

  Future<ApiResult<List<PartnerReservation>>> reservations() => _api.list(
      '/partner/reservations', 'reservations', PartnerReservation.fromJson);

  Future<ApiResult<List<AdminCustomer>>> customers() =>
      _api.list('/partner/customers', 'customers', AdminCustomer.fromJson);

  Future<ApiResult<PartnerListing>> save(PartnerListing listing) =>
      _api.request((http) async {
        final answer = listing.id == null
            ? await http.post(_listings, data: listing.toJson())
            : await http.put('$_listings/${listing.id}',
                data: listing.toJson());
        return PartnerListing.fromJson(
            answer.data['listing'] as Map<String, dynamic>);
      });

  Future<ApiResult<void>> setActive(PartnerListing listing, bool active) =>
      _api.send((http) => http.put('$_listings/${listing.id}',
          data: {...listing.toJson(), 'active': active}));

  /// Answers with the photo's address.
  Future<ApiResult<String>> uploadHotelPhoto(
          {required Uint8List bytes, required String filename}) =>
      _upload('/partner/hotel-images', bytes, filename);

  /// Answers with the photo's address.
  Future<ApiResult<String>> uploadCarPhoto(
          {required Uint8List bytes, required String filename}) =>
      _upload('/partner/car-images', bytes, filename);

  static Future<ApiResult<String>> _upload(
          String path, Uint8List bytes, String filename) =>
      _api.request((http) async {
        final answer = await http.post(
          path,
          data: FormData.fromMap({
            'image': MultipartFile.fromBytes(bytes, filename: filename),
          }),
        );
        final address = answer.data['image_url'] as String;
        return Uri.parse(ApiClient.baseUrl).resolve(address).toString();
      });

  Future<List<AirportOption>> airports(String query) async =>
      (await const AirportsRepository().find(query)).airports;

  Future<ApiResult<Map<String, dynamic>>> driver(int transferId) =>
      _api.request((http) async {
        final answer = await http.get(_driver(transferId));
        return Map<String, dynamic>.from(answer.data['driver'] as Map);
      });

  /// Empty texts take the driver off the ride.
  Future<ApiResult<void>> assignDriver(
    int transferId, {
    required String name,
    required String phone,
    required String plate,
    required String color,
    required String photoUrl,
  }) =>
      _api.send((http) => http.put(_driver(transferId), data: {
            'driver_name': name,
            'driver_phone': phone,
            'driver_photo_url': photoUrl,
            'vehicle_plate': plate,
            'vehicle_color': color,
          }));

  static String _driver(int transferId) =>
      '/partner/transfers/$transferId/driver';
}

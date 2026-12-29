import 'dart:typed_data';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/partner_dashboard_model.dart';
import '../../../models/user_model.dart';

/// What a partner company sees and changes of its own.
class PartnerRepository {
  const PartnerRepository();

  ApiService get _api => ApiService.instance;

  UserModel? get user => _api.currentUser;

  Future<ApiResult<PartnerDashboardData>> dashboard() =>
      _api.getPartnerDashboard();

  Future<ApiResult<List<PartnerListing>>> listings() =>
      _api.getPartnerListings();

  Future<ApiResult<List<PartnerReservation>>> reservations() =>
      _api.getPartnerReservations();

  Future<ApiResult<List<AdminCustomer>>> customers() =>
      _api.getPartnerCustomers();

  Future<ApiResult<PartnerListing>> save(PartnerListing listing) =>
      _api.savePartnerListing(listing);

  Future<ApiResult<void>> setActive(PartnerListing listing, bool active) =>
      _api.setPartnerListingActive(listing, active);

  /// Answers with the photo's address.
  Future<ApiResult<String>> uploadHotelPhoto(
          {required Uint8List bytes, required String filename}) =>
      _api.uploadPartnerHotelImage(bytes: bytes, filename: filename);

  /// Answers with the photo's address.
  Future<ApiResult<String>> uploadCarPhoto(
          {required Uint8List bytes, required String filename}) =>
      _api.uploadPartnerCarImage(bytes: bytes, filename: filename);

  Future<List<AirportOption>> airports(String query) =>
      _api.searchAirports(query);

  Future<ApiResult<Map<String, dynamic>>> driver(int transferId) =>
      _api.getTransferDriver(transferId);

  /// Empty texts take the driver off the ride.
  Future<ApiResult<void>> assignDriver(
    int transferId, {
    required String name,
    required String phone,
    required String plate,
    required String color,
    required String photoUrl,
  }) =>
      _api.assignTransferDriver(
        transferId,
        driverName: name,
        driverPhone: phone,
        vehiclePlate: plate,
        vehicleColor: color,
        driverPhotoUrl: photoUrl,
      );
}

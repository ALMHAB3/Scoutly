import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/customer_request.dart';

/// Passports customers add and the administrator decides on.
class PassportRequestsRepository {
  const PassportRequestsRepository();

  ApiService get _api => ApiService.instance;

  /// The name of the signed-in customer.
  String? get customerName => _api.currentUser?.name;

  /// Newest first.
  Future<ApiResult<List<PassportRequest>>> mine() => _api.getPassportRequests();

  Future<ApiResult<void>> send({
    required String fullName,
    required String nationality,
    required String passportNumber,
    required DateTime dateOfBirth,
    required DateTime passportExpiry,
    XFile? photo,
  }) =>
      _api.addPassport(
        fullName: fullName,
        nationality: nationality,
        passportNumber: passportNumber,
        dateOfBirth: dateOfBirth,
        passportExpiry: passportExpiry,
        photo: photo,
      );

  /// Admin only.
  Future<ApiResult<List<PassportRequest>>> forAdmin() =>
      _api.getAdminPassportRequests();

  /// Admin only.
  Future<ApiResult<Uint8List>> photo(int id) => _api.getPassportPhoto(id);

  /// Admin only.
  Future<ApiResult<void>> review(int id,
          {required bool approve, String? note}) =>
      _api.reviewPassportRequest(id, approve: approve, note: note);
}

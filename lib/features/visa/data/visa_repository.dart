import 'dart:typed_data';

import 'package:image_picker/image_picker.dart' show XFile;

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/visa_application.dart';

/// Visa applications, and the decisions of the administrator on them.
class VisaRepository {
  const VisaRepository();

  ApiService get _api => ApiService.instance;

  /// The phone number of the signed-in customer.
  String? get customerPhone => _api.currentUser?.phone;

  Future<ApiResult<List<VisaApplication>>> mine() => _api.getVisaApplications();

  Future<ApiResult<VisaApplication>> apply(VisaApplicationRequest request) =>
      _api.applyForVisa(request);

  /// The approval document at an application's `approvalDocumentUrl`.
  Future<ApiResult<Uint8List>> document(String path) =>
      _api.getVisaDocument(path);

  /// Admin only.
  Future<ApiResult<List<VisaApplication>>> forAdmin() =>
      _api.getAdminVisaApplications();

  /// Admin only.
  Future<ApiResult<VisaApplication>> sendToMinistry(int id,
          {String? reference}) =>
      _api.submitVisaToMinistry(id, ministryReference: reference);

  /// Admin only.
  Future<ApiResult<VisaApplication>> approve(int id,
          {String? visaNumber, XFile? document}) =>
      _api.reviewVisaApplication(id,
          approve: true, visaNumber: visaNumber, approvalDocument: document);

  /// Admin only.
  Future<ApiResult<VisaApplication>> reject(int id, {required String note}) =>
      _api.reviewVisaApplication(id, approve: false, note: note);
}

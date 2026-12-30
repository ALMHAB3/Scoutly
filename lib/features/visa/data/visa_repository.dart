import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/services/api_result.dart';
import '../../../models/visa_application.dart';

/// Visa applications, and the decisions of the administrator on them.
class VisaRepository {
  const VisaRepository();

  static ApiClient get _api => ApiClient.instance;

  static const _path = '/visa/applications';
  static const _forAdmin = '/admin/visa-applications';

  /// The phone number of the signed-in customer.
  String? get customerPhone => Session.instance.user?.phone;

  Future<ApiResult<List<VisaApplication>>> mine() =>
      _api.list(_path, 'applications', VisaApplication.fromJson);

  Future<ApiResult<VisaApplication>> apply(VisaApplicationRequest request) =>
      _send((http) => http.post(_path, data: request.toJson()));

  /// A request that answers with the application as it is now.
  static Future<ApiResult<VisaApplication>> _send(
          Future<Response<dynamic>> Function(Dio http) ask) =>
      _api.request((http) async {
        final answer = await ask(http);
        return VisaApplication.fromJson(
            Map<String, dynamic>.from(answer.data['application'] as Map));
      });

  /// The approval document at an application's `approvalDocumentUrl`.
  Future<ApiResult<Uint8List>> document(String path) =>
      _api.request((http) async {
        final answer = await http.get<List<int>>(
          // Never another host: the request carries the user's session.
          '/${path.replaceFirst(RegExp(r'^/+'), '')}',
          options: Options(responseType: ResponseType.bytes),
        );
        return Uint8List.fromList(answer.data!);
      });

  /// Admin only: every application, pending ones first.
  Future<ApiResult<List<VisaApplication>>> forAdmin() =>
      _api.list(_forAdmin, 'applications', VisaApplication.fromJson);

  /// Admin only: passes a pending application on to the Libyan ministry.
  Future<ApiResult<VisaApplication>> sendToMinistry(int id,
      {String? reference}) {
    final number = reference?.trim() ?? '';
    return _send((http) => http.post('$_forAdmin/$id/submit-ministry',
        data: {if (number.isNotEmpty) 'ministry_reference': number}));
  }

  /// Admin only.
  Future<ApiResult<VisaApplication>> approve(int id,
      {String? visaNumber, XFile? document}) {
    final number = visaNumber?.trim() ?? '';
    return _send((http) async => http.post(
          '$_forAdmin/$id/approve',
          data: number.isEmpty && document == null
              ? null
              : FormData.fromMap({
                  if (number.isNotEmpty) 'visa_number': number,
                  if (document != null)
                    'document': await _documentPart(document),
                }),
        ));
  }

  static Future<MultipartFile> _documentPart(XFile document) async {
    final given = document.name.trim();
    final name = given.isEmpty ? 'visa-approval.jpg' : given;
    final type = switch (name.toLowerCase().split('.').last) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    return MultipartFile.fromBytes(
      await document.readAsBytes(),
      filename: name,
      contentType: DioMediaType.parse(type),
    );
  }

  /// Admin only.
  Future<ApiResult<VisaApplication>> reject(int id, {required String note}) =>
      _send((http) => http.post('$_forAdmin/$id/reject', data: {'note': note}));
}

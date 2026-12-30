import 'dart:typed_data';

import 'package:dio/dio.dart' show FormData, Options, ResponseType;
import 'package:image_picker/image_picker.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/photo_part.dart';
import '../../../core/api/session.dart';
import '../../../core/services/api_result.dart';
import '../../../core/utils/iso_day.dart';
import '../../../models/customer_request.dart';
import 'send_review.dart';

/// Passports customers add and the administrator decides on.
class PassportRequestsRepository {
  const PassportRequestsRepository();

  static ApiClient get _api => ApiClient.instance;

  static const _forAdmin = '/admin/passport-requests';

  /// The name of the signed-in customer.
  String? get customerName => Session.instance.user?.name;

  /// Newest first.
  Future<ApiResult<List<PassportRequest>>> mine() =>
      _api.list('/passport-requests', 'requests', PassportRequest.fromJson);

  Future<ApiResult<void>> send({
    required String fullName,
    required String nationality,
    required String passportNumber,
    required DateTime dateOfBirth,
    required DateTime passportExpiry,
    XFile? photo,
  }) =>
      _api.send((http) async => http.post(
            '/passport-requests',
            data: FormData.fromMap({
              'full_name': fullName,
              'nationality': nationality,
              'passport_number': passportNumber,
              'date_of_birth': isoDay(dateOfBirth),
              'passport_expiry': isoDay(passportExpiry),
              if (photo != null) 'photo': await photoPart(photo),
            }),
          ));

  /// Admin only.
  Future<ApiResult<List<PassportRequest>>> forAdmin() =>
      _api.list(_forAdmin, 'requests', PassportRequest.fromJson);

  /// Admin only.
  Future<ApiResult<Uint8List>> photo(int id) => _api.request((http) async {
        final answer = await http.get<List<int>>('$_forAdmin/$id/photo',
            options: Options(responseType: ResponseType.bytes));
        return Uint8List.fromList(answer.data!);
      });

  /// Admin only.
  Future<ApiResult<void>> review(int id,
          {required bool approve, String? note}) =>
      sendReview(_forAdmin, id, approve: approve, note: note);
}

import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/requests/data/passport_requests_repository.dart';
import 'package:scoutly/features/requests/data/trip_requests_repository.dart';
import 'package:scoutly/models/customer_request.dart';

TripRequest trip({int id = 7, String status = 'approved'}) =>
    TripRequest.fromJson({
      'id': id,
      'offer_title': 'Ghadames',
      'price_per_person': 200.00,
      'travelers': 2,
      'status': status,
      'payable': status == 'approved',
    });

PassportRequest passport({int id = 3, String status = 'pending'}) =>
    PassportRequest.fromJson({
      'id': id,
      'full_name': 'سالم',
      'nationality': 'ليبيا',
      'passport_number': 'AB123',
      'date_of_birth': '1990-04-12',
      'passport_expiry': '2030-01-01',
      'status': status,
    });

class FakeTrips implements TripRequestsRepository {
  ApiResult<List<TripRequest>> list = ApiResult.success([trip()]);
  ApiResult<void> sent = ApiResult.success();
  ApiResult<void> reviewed = ApiResult.success();

  /// Answers of [settle], in order.
  final settled = <ApiResult<bool>>[];
  final calls = <Object>[];

  @override
  String? customerPhone = '0911234567';

  @override
  Future<ApiResult<List<TripRequest>>> mine() async {
    calls.add('mine');
    return list;
  }

  @override
  Future<ApiResult<List<TripRequest>>> forAdmin() async {
    calls.add('forAdmin');
    return list;
  }

  @override
  Future<ApiResult<void>> send({
    required String offerId,
    required DateTime startDate,
    required int travelers,
    required String phone,
    required String note,
  }) async {
    calls.add(('send', offerId, startDate, travelers, phone, note));
    return sent;
  }

  @override
  Future<ApiResult<bool>> settle(int id, {int? attemptId}) async {
    calls.add(('settle', id, attemptId));
    return settled.removeAt(0);
  }

  @override
  Future<ApiResult<void>> review(int id,
      {required bool approve, String? note}) async {
    calls.add(('review', id, approve, note));
    return reviewed;
  }
}

class FakePassports implements PassportRequestsRepository {
  ApiResult<List<PassportRequest>> list = ApiResult.success([passport()]);
  ApiResult<void> sent = ApiResult.success();
  final calls = <Object>[];

  @override
  String? customerName = 'سالم';

  @override
  Future<ApiResult<List<PassportRequest>>> mine() async => list;

  @override
  Future<ApiResult<List<PassportRequest>>> forAdmin() async => list;

  @override
  Future<ApiResult<void>> send({
    required String fullName,
    required String nationality,
    required String passportNumber,
    required DateTime dateOfBirth,
    required DateTime passportExpiry,
    XFile? photo,
  }) async {
    calls.add((fullName, nationality, passportNumber, photo?.path));
    return sent;
  }

  @override
  Future<ApiResult<Uint8List>> photo(int id) async =>
      ApiResult.success(Uint8List.fromList([id]));

  @override
  Future<ApiResult<void>> review(int id,
      {required bool approve, String? note}) async {
    calls.add(('review', id, approve, note));
    return ApiResult.success();
  }
}

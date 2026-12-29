import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/visa/data/visa_repository.dart';
import 'package:scoutly/models/visa_application.dart';

VisaApplication visa({
  int id = 3,
  String status = 'pending',
  String? ministryRef,
  String? code,
  String? docUrl,
  String? docName,
}) =>
    VisaApplication.fromJson({
      'id': id,
      'reference': 'LYV-ABCDEFGH',
      'full_name': 'Maria Rossi',
      'nationality': 'Italy',
      'passport_number': 'YA1234567',
      'passport_expiry': '2030-01-01',
      'date_of_birth': '1990-04-12',
      'email': 'maria@example.com',
      'phone': '+39 333 123 4567',
      'arrival_date': '2026-12-20',
      'stay_days': 14,
      'purpose': 'tourism',
      'status': status,
      if (ministryRef != null) 'ministry_reference': ministryRef,
      if (status == 'approved') ...{
        'visa_number': 'LY-EV-2026-ABC123',
        'valid_from': '2026-12-20',
        'valid_until': '2027-01-03',
        'esim_activation_code': code,
        'esim_plan': '20 GB internet + 100 local minutes',
        if (docUrl != null) 'approval_document_url': docUrl,
        if (docName != null) 'approval_document_name': docName,
      },
    });

class FakeVisas implements VisaRepository {
  FakeVisas([List<VisaApplication>? items])
      : list = ApiResult.success(items ?? [visa()]);

  ApiResult<List<VisaApplication>> list;

  /// Answers of [apply], [sendToMinistry], [approve] and [reject].
  ApiResult<VisaApplication> answer = ApiResult.success(visa());
  ApiResult<Uint8List> file = ApiResult.success(Uint8List(0));
  final calls = <Object>[];

  VisaApplicationRequest? sent;
  XFile? sentDocument;

  @override
  String? customerPhone;

  @override
  Future<ApiResult<List<VisaApplication>>> mine() async {
    calls.add('mine');
    return list;
  }

  @override
  Future<ApiResult<List<VisaApplication>>> forAdmin() async {
    calls.add('forAdmin');
    return list;
  }

  @override
  Future<ApiResult<VisaApplication>> apply(
      VisaApplicationRequest request) async {
    sent = request;
    return answer;
  }

  @override
  Future<ApiResult<Uint8List>> document(String path) async {
    calls.add(path);
    return file;
  }

  @override
  Future<ApiResult<VisaApplication>> sendToMinistry(int id,
      {String? reference}) async {
    calls.add(('ministry', id, reference));
    return answer;
  }

  @override
  Future<ApiResult<VisaApplication>> approve(int id,
      {String? visaNumber, XFile? document}) async {
    calls.add(('approve', id, visaNumber));
    sentDocument = document;
    return answer;
  }

  @override
  Future<ApiResult<VisaApplication>> reject(int id,
      {required String note}) async {
    calls.add(('reject', id, note));
    return answer;
  }
}

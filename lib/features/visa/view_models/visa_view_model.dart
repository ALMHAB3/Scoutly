import 'dart:typed_data';

import '../../../core/mvvm/list_view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/visa_application.dart';
import '../data/visa_repository.dart';

/// The approval document of an issued visa.
class VisaDocument {
  const VisaDocument(this.bytes);

  final Uint8List bytes;

  /// Everything else the server accepts is a picture.
  bool get isPdf => String.fromCharCodes(bytes.take(5)) == '%PDF-';
}

/// Visa applications whose approval document can be opened.
abstract class VisaListViewModel extends ListViewModel<VisaApplication> {
  VisaListViewModel(this._visas, super.load);

  final VisaRepository _visas;
  final _opening = <int>{};

  bool isOpening(int id) => _opening.contains(id);

  /// Without data when there is no document to show.
  Future<ApiResult<VisaDocument>> open(VisaApplication application) async {
    _opening.add(application.id);
    notifyListeners();
    final result = await _visas.document(application.approvalDocumentUrl!);
    _opening.remove(application.id);
    notifyListeners();
    if (result.isFailure) return ApiResult.failure(result.errorMessage!);
    final bytes = result.data;
    return ApiResult.success(
        bytes == null || bytes.isEmpty ? null : VisaDocument(bytes));
  }
}

/// The customer's own applications.
class VisaViewModel extends VisaListViewModel {
  VisaViewModel({VisaRepository visas = const VisaRepository()})
      : super(visas, visas.mine);

  /// One application at a time; the server checks it as well, so a list that
  /// could not be read does not stand in the way.
  bool get canApply =>
      !isReading &&
      (error != null || !(items ?? const []).any((v) => v.isUnderReview));
}

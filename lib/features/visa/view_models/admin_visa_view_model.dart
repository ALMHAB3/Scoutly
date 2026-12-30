import 'package:file_selector/file_selector.dart' show XTypeGroup, openFile;
import 'package:image_picker/image_picker.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/visa_application.dart';
import '../data/visa_repository.dart';
import 'visa_view_model.dart';

/// Every application: the administrator sends it to the ministry, then adds
/// the ministry's approval or the reason of a rejection.
class AdminVisaViewModel extends VisaListViewModel {
  AdminVisaViewModel({
    VisaRepository visas = const VisaRepository(),
    Future<XFile?> Function() pickPdf = _pdfFromDevice,
    Future<XFile?> Function() pickImage = _imageFromGallery,
  })  : _visas = visas,
        _pickPdf = pickPdf,
        _pickImage = pickImage,
        super(visas, visas.forAdmin);

  final VisaRepository _visas;
  final Future<XFile?> Function() _pickPdf;
  final Future<XFile?> Function() _pickImage;
  final _busy = <int>{};

  static Future<XFile?> _pdfFromDevice() => openFile(acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          mimeTypes: ['application/pdf'],
          uniformTypeIdentifiers: ['com.adobe.pdf'],
        ),
      ]);

  static Future<XFile?> _imageFromGallery() =>
      ImagePicker().pickImage(source: ImageSource.gallery);

  /// The server is storing a decision on this application.
  bool isBusy(int id) => _busy.contains(id);

  Future<ApiResult<VisaApplication>> sendToMinistry(int id, String reference) =>
      _decide(id, _visas.sendToMinistry(id, reference: _optional(reference)));

  Future<ApiResult<VisaApplication>> approve(int id,
          {required String visaNumber, XFile? document}) =>
      _decide(
          id,
          _visas.approve(id,
              visaNumber: _optional(visaNumber), document: document));

  Future<ApiResult<VisaApplication>> reject(int id, String note) =>
      _decide(id, _visas.reject(id, note: note));

  /// Chooses the file of one approval.
  ApprovalFileViewModel newApproval() =>
      ApprovalFileViewModel(pickPdf: _pickPdf, pickImage: _pickImage);

  static String? _optional(String text) =>
      text.trim().isEmpty ? null : text.trim();

  Future<ApiResult<VisaApplication>> _decide(
      int id, Future<ApiResult<VisaApplication>> decision) async {
    _busy.add(id);
    notifyListeners();
    final result = await decision;
    _busy.remove(id);
    if (result.data case final updated?) {
      replace((application) => application.id == updated.id, updated);
    } else {
      notifyListeners();
    }
    return result;
  }
}

enum ApprovalFileProblem { tooLarge, unreadable }

/// The ministry's approval: a PDF or a picture.
class ApprovalFileViewModel extends ViewModel {
  ApprovalFileViewModel({
    required Future<XFile?> Function() pickPdf,
    required Future<XFile?> Function() pickImage,
  })  : _pickPdf = pickPdf,
        _pickImage = pickImage;

  /// What the server accepts.
  static const _maxBytes = 5 * 1024 * 1024;

  final Future<XFile?> Function() _pickPdf;
  final Future<XFile?> Function() _pickImage;

  XFile? get file => _file;
  XFile? _file;

  ApprovalFileProblem? get problem => _problem;
  ApprovalFileProblem? _problem;

  Future<void> choosePdf() => _choose(_pickPdf);
  Future<void> chooseImage() => _choose(_pickImage);

  Future<void> _choose(Future<XFile?> Function() pick) async {
    XFile? picked;
    ApprovalFileProblem? problem;
    try {
      picked = await pick();
      if (picked == null) return;
      if (await picked.length() > _maxBytes) {
        problem = ApprovalFileProblem.tooLarge;
      }
    } catch (_) {
      problem = ApprovalFileProblem.unreadable;
    }
    _file = problem == null ? picked : null;
    _problem = problem;
    notifyListeners();
  }
}

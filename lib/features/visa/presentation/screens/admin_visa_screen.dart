import 'package:file_selector/file_selector.dart' show XTypeGroup, openFile;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/security/no_screenshot_mixin.dart';
import '../../../../core/services/api_result.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/visa_application.dart';
import 'visa_screen.dart';

typedef VisaMinistrySubmitter = Future<ApiResult<VisaApplication>> Function(
  int id, {
  String? ministryReference,
});

typedef VisaReviewer = Future<ApiResult<VisaApplication>> Function(
  int id, {
  required bool approve,
  String? note,
  String? visaNumber,
  XFile? approvalDocument,
});

/// Admin review of Libyan visa applications:
/// 1. Forward pending applications to the Ministry.
/// 2. Upload the Ministry's official approval document (and optional visa number),
///    or record a rejection with a reason.
class AdminVisaScreen extends StatefulWidget {
  final VisaApplicationsLoader? loader;
  final VisaMinistrySubmitter? ministrySubmitter;
  final VisaReviewer? reviewer;

  final Future<XFile?> Function() pickPdf;

  /// Shown inside another screen, without a bar of its own.
  final bool embedded;

  const AdminVisaScreen({
    super.key,
    this.loader,
    this.ministrySubmitter,
    this.reviewer,
    this.pickPdf = _pickPdf,
    this.embedded = false,
  });

  static Future<XFile?> _pickPdf() => openFile(acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          mimeTypes: ['application/pdf'],
          uniformTypeIdentifiers: ['com.adobe.pdf'],
        ),
      ]);

  @override
  State<AdminVisaScreen> createState() => _AdminVisaScreenState();
}

class _AdminVisaScreenState extends State<AdminVisaScreen>
    with NoScreenshotMixin {
  List<VisaApplication> _applications = const [];
  bool _loading = true;
  bool _failed = false;
  int? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final loader =
        widget.loader ?? ApiService.instance.getAdminVisaApplications;
    final result = await loader();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = result.isFailure;
      _applications = result.data ?? const [];
    });
  }

  bool get _isAr =>
      AppLocalizations.of(context).localeName.toLowerCase().startsWith('ar');

  Future<String?> _askReason() {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.visaReject),
        content: TextField(
          controller: controller,
          maxLength: 500,
          decoration: InputDecoration(labelText: l10n.visaRejectReason),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child:
                Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: Text(l10n.visaReject),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  Future<String?> _askMinistryReference() => showDialog<String>(
        context: context,
        builder: (_) => _MinistryRefDialog(isAr: _isAr),
      );

  Future<({String visaNumber, XFile? document})?> _askApprovalUpload() =>
      showDialog<({String visaNumber, XFile? document})>(
        context: context,
        builder: (_) =>
            _UploadApprovalDialog(isAr: _isAr, pickPdf: widget.pickPdf),
      );

  Future<void> _submitToMinistry(VisaApplication application) async {
    final ref = await _askMinistryReference();
    if (ref == null || !mounted) return;
    setState(() => _busyId = application.id);
    final submitter =
        widget.ministrySubmitter ?? ApiService.instance.submitVisaToMinistry;
    final result = await submitter(
      application.id,
      ministryReference: ref.trim().isEmpty ? null : ref.trim(),
    );
    if (!mounted) return;
    setState(() => _busyId = null);
    if (result.isFailure || result.data == null) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).genericError);
      return;
    }
    _replaceApplication(result.data!);
  }

  Future<void> _uploadApproval(VisaApplication application) async {
    final payload = await _askApprovalUpload();
    if (payload == null || !mounted) return;
    setState(() => _busyId = application.id);
    final review = widget.reviewer ?? ApiService.instance.reviewVisaApplication;
    final result = await review(
      application.id,
      approve: true,
      visaNumber: payload.visaNumber.isEmpty ? null : payload.visaNumber,
      approvalDocument: payload.document,
    );
    if (!mounted) return;
    setState(() => _busyId = null);
    if (result.isFailure || result.data == null) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).genericError);
      return;
    }
    _replaceApplication(result.data!);
  }

  Future<void> _reject(VisaApplication application) async {
    final note = await _askReason();
    if (note == null || !mounted) return;
    setState(() => _busyId = application.id);
    final review = widget.reviewer ?? ApiService.instance.reviewVisaApplication;
    final result = await review(application.id, approve: false, note: note);
    if (!mounted) return;
    setState(() => _busyId = null);
    if (result.isFailure || result.data == null) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).genericError);
      return;
    }
    _replaceApplication(result.data!);
  }

  void _replaceApplication(VisaApplication updated) {
    setState(() {
      _applications = [
        for (final a in _applications) a.id == updated.id ? updated : a,
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: widget.embedded ? null : AppBar(title: Text(l10n.visaAdminTitle)),
      body: _loading
          ? const Center(child: ScoutlyLoadingIndicator())
          : ScoutlyRefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_failed)
                    AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: l10n.visaLoadFailed,
                      isError: true,
                      actions: [
                        AppButton.label(
                          text: l10n.retry,
                          expand: false,
                          onPressed: _load,
                        ),
                      ],
                    )
                  else if (_applications.isEmpty)
                    AppEmptyState(
                      icon: Icons.assignment_outlined,
                      title: l10n.visaAdminEmpty,
                    )
                  else
                    for (final application in _applications) ...[
                      VisaApplicationCard(
                        application: application,
                        actions: application.isUnderReview
                            ? _ReviewDetails(
                                application: application,
                                busy: _busyId == application.id,
                                onSubmitToMinistry: () =>
                                    _submitToMinistry(application),
                                onUploadApproval: () =>
                                    _uploadApproval(application),
                                onReject: () => _reject(application),
                              )
                            : null,
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
    );
  }
}

class _ReviewDetails extends StatelessWidget {
  final VisaApplication application;
  final bool busy;
  final VoidCallback onSubmitToMinistry;
  final VoidCallback onUploadApproval;
  final VoidCallback onReject;

  const _ReviewDetails({
    required this.application,
    required this.busy,
    required this.onSubmitToMinistry,
    required this.onUploadApproval,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isAr = l10n.localeName.toLowerCase().startsWith('ar');
    final muted = TextStyle(color: context.uiMuted, fontSize: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${l10n.visaNationality}: ${application.nationality}',
            style: muted),
        Text(
            '${l10n.visaPassportNumber}: ${application.passportNumber}'
            ' · ${visaDate(context, application.passportExpiry)}',
            style: muted),
        Text(
            '${l10n.visaDateOfBirth}: '
            '${visaDate(context, application.dateOfBirth)}',
            style: muted),
        Text('${application.email} · ${application.phone}', style: muted),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: AppButton(
                key: ValueKey('visa-reject-${application.id}'),
                onPressed: busy ? null : onReject,
                variant: AppButtonVariant.secondary,
                child: Text(l10n.visaReject),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: application.isPending
                  ? AppButton(
                      key: ValueKey('visa-send-ministry-${application.id}'),
                      onPressed: busy ? null : onSubmitToMinistry,
                      loading: busy,
                      child: Text(isAr ? 'إرسال للوزارة' : 'Send to Ministry'),
                    )
                  : AppButton(
                      key: ValueKey('visa-approve-${application.id}'),
                      onPressed: busy ? null : onUploadApproval,
                      loading: busy,
                      child: Text(isAr ? 'رفع الموافقة' : 'Upload approval'),
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MinistryRefDialog extends StatefulWidget {
  final bool isAr;
  const _MinistryRefDialog({required this.isAr});

  @override
  State<_MinistryRefDialog> createState() => _MinistryRefDialogState();
}

class _MinistryRefDialogState extends State<_MinistryRefDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isAr;
    return AlertDialog(
      title: Text(isAr ? 'إرسال الطلب إلى الوزارة' : 'Submit to Ministry'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            isAr
                ? 'سيتم تحويل حالة الطلب إلى «أُرسل إلى الوزارة» حتى تصل الموافقة الرسمية لرفعها للمسافر.'
                : 'This marks the application as forwarded to the Ministry until official approval arrives.',
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('visa-ministry-ref-input'),
            controller: _controller,
            maxLength: 64,
            decoration: InputDecoration(
              labelText: isAr
                  ? 'رقم مرجع الوزارة (اختياري)'
                  : 'Ministry reference (optional)',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          key: const ValueKey('visa-confirm-ministry-submit'),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(isAr ? 'تأكيد الإرسال' : 'Confirm send'),
        ),
      ],
    );
  }
}

class _UploadApprovalDialog extends StatefulWidget {
  final bool isAr;
  final Future<XFile?> Function() pickPdf;
  const _UploadApprovalDialog({required this.isAr, required this.pickPdf});

  @override
  State<_UploadApprovalDialog> createState() => _UploadApprovalDialogState();
}

class _UploadApprovalDialogState extends State<_UploadApprovalDialog> {
  final _visaNumberController = TextEditingController();

  /// What the server accepts.
  static const _maxBytes = 5 * 1024 * 1024;
  XFile? _selectedFile;
  String? _fileError;

  Future<void> _pick(Future<XFile?> Function() picker) async {
    XFile? picked;
    String? error;
    try {
      picked = await picker();
      if (picked == null) return;
      if (await picked.length() > _maxBytes) {
        error = widget.isAr
            ? 'الملف أكبر من 5 ميغابايت.'
            : 'The file is larger than 5 MB.';
      }
    } catch (_) {
      error = widget.isAr ? 'تعذر فتح الملف.' : 'The file could not be opened.';
    }
    if (!mounted) return;
    setState(() {
      _selectedFile = error == null ? picked : null;
      _fileError = error;
    });
  }

  @override
  void dispose() {
    _visaNumberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isAr;
    return AlertDialog(
      title: Text(
          isAr ? 'رفع موافقة التأشيرة من الوزارة' : 'Upload Ministry approval'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('visa-official-number-input'),
            controller: _visaNumberController,
            maxLength: 32,
            decoration: InputDecoration(
              labelText: isAr
                  ? 'رقم التأشيرة الصادر عن الوزارة (اختياري)'
                  : 'Official Ministry visa number (optional)',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const ValueKey('visa-pick-approval-pdf'),
            onPressed: () => _pick(widget.pickPdf),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(isAr ? 'اختيار ملف PDF' : 'Choose a PDF file'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('visa-pick-approval-file'),
            onPressed: () => _pick(
                () => ImagePicker().pickImage(source: ImageSource.gallery)),
            icon: const Icon(Icons.image_outlined),
            label: Text(isAr ? 'اختيار صورة' : 'Choose an image'),
          ),
          if (_selectedFile case final file?) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.check_circle_rounded,
                    size: 18, color: context.uiSuccess),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(file.name,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ],
          if (_fileError case final error?) ...[
            const SizedBox(height: 10),
            Text(error, style: TextStyle(color: context.uiDanger)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          key: const ValueKey('visa-confirm-upload-approval'),
          onPressed: () => Navigator.pop(
            context,
            (
              visaNumber: _visaNumberController.text.trim(),
              document: _selectedFile,
            ),
          ),
          child: Text(isAr ? 'رفع واعتماد' : 'Upload & approve'),
        ),
      ],
    );
  }
}

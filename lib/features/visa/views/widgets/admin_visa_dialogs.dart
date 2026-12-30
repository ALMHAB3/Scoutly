import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/admin_visa_view_model.dart';

bool _isArabic(BuildContext context) =>
    AppLocalizations.of(context).localeName.toLowerCase().startsWith('ar');

/// Asks for the ministry's reference; pops with it, empty when there is none.
class MinistryReferenceDialog extends StatefulWidget {
  const MinistryReferenceDialog({super.key});

  @override
  State<MinistryReferenceDialog> createState() =>
      _MinistryReferenceDialogState();
}

class _MinistryReferenceDialogState extends State<MinistryReferenceDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = _isArabic(context);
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

/// Asks why an application is rejected; pops with the reason.
class RejectVisaDialog extends StatefulWidget {
  const RejectVisaDialog({super.key});

  @override
  State<RejectVisaDialog> createState() => _RejectVisaDialogState();
}

class _RejectVisaDialogState extends State<RejectVisaDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.visaReject),
      content: TextField(
        controller: _controller,
        maxLength: 500,
        decoration: InputDecoration(labelText: l10n.visaRejectReason),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        TextButton(
          key: const ValueKey('visa-confirm-reject'),
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.visaReject),
        ),
      ],
    );
  }
}

typedef VisaApproval = ({String visaNumber, XFile? document});

/// Takes the ministry's approval; pops with a [VisaApproval].
class UploadApprovalDialog extends StatefulWidget {
  const UploadApprovalDialog({super.key, required this.create});

  final ApprovalFileViewModel Function() create;

  @override
  State<UploadApprovalDialog> createState() => _UploadApprovalDialogState();
}

class _UploadApprovalDialogState extends State<UploadApprovalDialog> {
  late final _approval = widget.create();
  final _visaNumberController = TextEditingController();

  @override
  void dispose() {
    _visaNumberController.dispose();
    _approval.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _approval,
        builder: (context, _) => _dialog(context),
      );

  Widget _dialog(BuildContext context) {
    final isAr = _isArabic(context);
    final error = switch (_approval.problem) {
      ApprovalFileProblem.tooLarge =>
        isAr ? 'الملف أكبر من 5 ميغابايت.' : 'The file is larger than 5 MB.',
      ApprovalFileProblem.unreadable =>
        isAr ? 'تعذر فتح الملف.' : 'The file could not be opened.',
      null => null,
    };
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
            onPressed: _approval.choosePdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(isAr ? 'اختيار ملف PDF' : 'Choose a PDF file'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('visa-pick-approval-file'),
            onPressed: _approval.chooseImage,
            icon: const Icon(Icons.image_outlined),
            label: Text(isAr ? 'اختيار صورة' : 'Choose an image'),
          ),
          if (_approval.file case final file?) ...[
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
          if (error != null) ...[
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
              document: _approval.file,
            ),
          ),
          child: Text(isAr ? 'رفع واعتماد' : 'Upload & approve'),
        ),
      ],
    );
  }
}

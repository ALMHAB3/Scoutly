import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/pdf_saving.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/visa_application.dart';
import '../../view_models/visa_view_model.dart';

String visaStatusLabel(AppLocalizations l10n, VisaApplication application) {
  final isAr = l10n.localeName.toLowerCase().startsWith('ar');
  return switch (application.status) {
    'submitted_to_ministry' =>
      isAr ? 'أُرسل إلى الوزارة' : 'Submitted to Ministry',
    'approved' => l10n.visaStatusApproved,
    'rejected' => l10n.visaStatusRejected,
    _ => l10n.visaStatusPending,
  };
}

Color visaStatusColor(VisaApplication application) =>
    switch (application.status) {
      'submitted_to_ministry' => AppColors.primaryLight,
      'approved' => AppColors.accentGreen,
      'rejected' => AppColors.accentRed,
      _ => AppColors.accentOrange,
    };

String visaDate(BuildContext context, DateTime? date) => date == null
    ? '—'
    : MaterialLocalizations.of(context).formatMediumDate(date);

/// One application: status, and for an approved visa the visa details and
/// the SIM activation code (text, copy button and QR code).
class VisaApplicationCard extends StatelessWidget {
  final VisaApplication application;
  final VisaListViewModel visas;
  final Widget? actions;

  const VisaApplicationCard({
    super.key,
    required this.application,
    required this.visas,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = context.uiAccent(visaStatusColor(application));
    final muted = TextStyle(color: context.uiMuted, fontSize: 12);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      application.fullName,
                      style: TextStyle(
                        color: context.uiInk,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text('${l10n.visaReference}: ${application.reference}',
                        style: muted),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  visaStatusLabel(l10n, application),
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${visaDate(context, application.arrivalDate)} · '
            '${l10n.visaStayLength(application.stayDays)}',
            style: muted,
          ),
          if (application.isPending) ...[
            const SizedBox(height: 8),
            Text(l10n.visaPendingNote, style: muted),
          ],
          if (application.isSubmittedToMinistry) ...[
            const SizedBox(height: 8),
            Text(
              l10n.localeName.toLowerCase().startsWith('ar')
                  ? 'تم إرسال طلبك إلى الوزارة وبانتظار صدور موافقة التأشيرة ورفعها هنا.'
                  : 'Your application has been submitted to the Ministry and is awaiting visa issuance.',
              style: muted,
            ),
            if (application.ministryReference != null) ...[
              const SizedBox(height: 4),
              Text(
                l10n.localeName.toLowerCase().startsWith('ar')
                    ? 'مرجع الوزارة: ${application.ministryReference}'
                    : 'Ministry ref: ${application.ministryReference}',
                style: TextStyle(
                  color: context.uiInk,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
          if (application.isRejected && application.reviewNote != null) ...[
            const SizedBox(height: 8),
            Text(
              l10n.visaRejectedReason(application.reviewNote!),
              style: TextStyle(color: context.uiDanger, fontSize: 12),
            ),
          ],
          if (application.isApproved) ...[
            const Divider(height: 22),
            Text('${l10n.visaNumber}: ${application.visaNumber ?? '—'}',
                style: TextStyle(
                  color: context.uiInk,
                  fontWeight: FontWeight.w700,
                )),
            if (application.ministryReference != null) ...[
              const SizedBox(height: 2),
              Text(
                l10n.localeName.toLowerCase().startsWith('ar')
                    ? 'مرجع الوزارة: ${application.ministryReference}'
                    : 'Ministry ref: ${application.ministryReference}',
                style: muted,
              ),
            ],
            const SizedBox(height: 2),
            Text(
              l10n.visaValidity(
                visaDate(context, application.validFrom),
                visaDate(context, application.validUntil),
              ),
              style: muted,
            ),
            if (application.approvalDocumentUrl != null) ...[
              const SizedBox(height: 12),
              _ApprovalDocumentPanel(application: application, visas: visas),
            ],
            if (application.simActivationCode != null) ...[
              const SizedBox(height: 14),
              _SimCodePanel(
                code: application.simActivationCode!,
                plan: application.simPlan,
              ),
            ],
          ],
          if (actions != null) ...[
            const SizedBox(height: 12),
            actions!,
          ],
        ],
      ),
    );
  }
}

class _ApprovalDocumentPanel extends StatelessWidget {
  final VisaApplication application;
  final VisaListViewModel visas;
  const _ApprovalDocumentPanel({
    required this.application,
    required this.visas,
  });

  Future<void> _open(BuildContext context, bool isAr) async {
    final result = await visas.open(application);
    if (!context.mounted) return;
    final failed =
        isAr ? 'تعذر فتح وثيقة الموافقة.' : 'Could not open approval document.';
    final document = result.data;
    if (document == null) {
      AppSnackbar.error(context, result.errorMessage ?? failed);
      return;
    }
    if (document.isPdf) {
      final name = (application.approvalDocumentName ?? '').trim();
      try {
        final isInDownloads = await savePdf(
            document.bytes, name.isEmpty ? 'visa-approval.pdf' : name);
        if (isInDownloads && context.mounted) {
          AppSnackbar.success(
              context, AppLocalizations.of(context).pdfInDownloads);
        }
      } catch (_) {
        if (context.mounted) AppSnackbar.error(context, failed);
      }
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.memory(
            document.bytes,
            key: const ValueKey('visa-document-image'),
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAr =
        AppLocalizations.of(context).localeName.toLowerCase().startsWith('ar');
    final name = (application.approvalDocumentName ?? '').trim();
    final isPdf = name.toLowerCase().endsWith('.pdf');
    final displayName = name.isNotEmpty
        ? name
        : (isAr ? 'وثيقة موافقة التأشيرة' : 'Visa approval document');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.accentGreen.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.accentGreen.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_outlined, color: AppColors.accentGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAr ? 'موافقة الوزارة الرسمية' : 'Ministry visa approval',
                  style: const TextStyle(
                    color: AppColors.accentGreen,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            key: const ValueKey('visa-open-approval-doc'),
            onPressed: visas.isOpening(application.id)
                ? null
                : () => _open(context, isAr),
            icon: Icon(
                isPdf ? Icons.download_rounded : Icons.open_in_new_rounded,
                size: 16),
            label: Text(isPdf
                ? (isAr ? 'تنزيل' : 'Download')
                : (isAr ? 'عرض' : 'View')),
          ),
        ],
      ),
    );
  }
}

class _SimCodePanel extends StatelessWidget {
  final String code;
  final String? plan;
  const _SimCodePanel({required this.code, this.plan});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.uiTint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.sim_card_rounded, color: context.uiPrimary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.visaSimTitle,
                  style: TextStyle(
                    color: context.uiPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (plan != null) ...[
            const SizedBox(height: 4),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(plan!,
                  style: TextStyle(color: context.uiMuted, fontSize: 12)),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            color: AppColors.white,
            padding: const EdgeInsets.all(8),
            child: QrImageView(
              data: code,
              size: 150,
              backgroundColor: AppColors.white,
            ),
          ),
          const SizedBox(height: 10),
          Text(l10n.visaSimCode,
              style: TextStyle(color: context.uiMuted, fontSize: 12)),
          // The code is Latin letters and digits: keep it left-to-right.
          Directionality(
            textDirection: TextDirection.ltr,
            child: SelectableText(
              code,
              key: const ValueKey('visa-sim-code'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.uiPrimary,
                fontSize: 18,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 6),
          AppButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) {
                AppSnackbar.success(context, l10n.visaCodeCopied);
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(l10n.visaCopyCode),
            variant: AppButtonVariant.text,
          ),
          Text(
            l10n.visaSimHint,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.uiMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

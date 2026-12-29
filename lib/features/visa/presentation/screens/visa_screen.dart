import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/api_result.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/visa_application.dart';
import 'visa_apply_screen.dart';
import '../../../../core/security/no_screenshot_mixin.dart';

typedef VisaApplicationsLoader = Future<ApiResult<List<VisaApplication>>>
    Function();

typedef VisaDocumentLoader = Future<ApiResult<Uint8List>> Function(String url);

/// Libya visa hub: the traveler's applications, the issued visa and the
/// prepaid SIM (calls + internet) code that comes with an approved visa.
class VisaScreen extends StatefulWidget {
  final VisaApplicationsLoader? loader;
  final VisaSubmitter? submitter;

  const VisaScreen({super.key, this.loader, this.submitter});

  @override
  State<VisaScreen> createState() => _VisaScreenState();
}

class _VisaScreenState extends State<VisaScreen> with NoScreenshotMixin {
  List<VisaApplication> _applications = const [];
  bool _loading = true;
  bool _failed = false;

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
    final loader = widget.loader ?? ApiService.instance.getVisaApplications;
    final result = await loader();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = result.isFailure;
      _applications = result.data ?? const [];
    });
  }

  Future<void> _apply() async {
    final submitted = await Navigator.of(context).push<VisaApplication>(
      MaterialPageRoute(
        builder: (_) => VisaApplyScreen(submitter: widget.submitter),
      ),
    );
    if (submitted == null || !mounted) return;
    AppSnackbar.success(context, AppLocalizations.of(context).visaSubmitted);
    await _load();
  }

  bool get _hasPending => _applications.any((a) => a.isUnderReview);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.visaTitle)),
      body: ScoutlyRefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _IntroCard(text: l10n.visaIntro),
            const SizedBox(height: 14),
            AppButton.icon(
              key: const ValueKey('visa-apply'),
              onPressed: _loading || _hasPending ? null : _apply,
              icon: const Icon(Icons.assignment_ind_outlined),
              label: Text(l10n.visaApply),
            ),
            const SizedBox(height: 18),
            if (_loading)
              Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                  child: ScoutlyLoadingIndicator(),
                ),
              )
            else if (_failed)
              AppEmptyState(
                icon: Icons.cloud_off_rounded,
                title: l10n.visaLoadFailed,
                isError: true,
                actions: [
                  AppButton.label(
                    text: l10n.retry,
                    expand: false,
                    variant: AppButtonVariant.secondary,
                    onPressed: _load,
                  ),
                ],
              )
            else if (_applications.isEmpty)
              AppEmptyState(
                icon: Icons.assignment_outlined,
                title: l10n.visaNoApplications,
              )
            else
              for (final application in _applications) ...[
                VisaApplicationCard(application: application),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  final String text;
  const _IntroCard({required this.text});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      gradient: const LinearGradient(
        colors: [AppColors.primary, AppColors.primaryLight],
      ),
      child: Row(
        children: [
          const Icon(Icons.travel_explore_rounded,
              color: AppColors.white, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.white,
                fontSize: 13,
                height: 1.4,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
  final Widget? actions;
  final VisaDocumentLoader? documentLoader;

  const VisaApplicationCard({
    super.key,
    required this.application,
    this.actions,
    this.documentLoader,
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
              _ApprovalDocumentPanel(
                url: application.approvalDocumentUrl!,
                name: application.approvalDocumentName,
                loader: documentLoader ?? ApiService.instance.getVisaDocument,
              ),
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

class _ApprovalDocumentPanel extends StatefulWidget {
  final String url;
  final String? name;
  final VisaDocumentLoader loader;
  const _ApprovalDocumentPanel({
    required this.url,
    required this.loader,
    this.name,
  });

  @override
  State<_ApprovalDocumentPanel> createState() => _ApprovalDocumentPanelState();
}

class _ApprovalDocumentPanelState extends State<_ApprovalDocumentPanel> {
  bool _opening = false;

  Future<void> _open(bool isAr) async {
    setState(() => _opening = true);
    final result = await widget.loader(widget.url);
    if (!mounted) return;
    setState(() => _opening = false);
    final failed =
        isAr ? 'تعذر فتح وثيقة الموافقة.' : 'Could not open approval document.';
    final bytes = result.data;
    if (result.isFailure || bytes == null || bytes.isEmpty) {
      AppSnackbar.error(context, result.errorMessage ?? failed);
      return;
    }
    if (String.fromCharCodes(bytes.take(5)) == '%PDF-') {
      final name = (widget.name ?? '').trim();
      try {
        await Printing.sharePdf(
          bytes: bytes,
          filename: name.isEmpty ? 'visa-approval.pdf' : name,
        );
      } catch (_) {
        if (mounted) AppSnackbar.error(context, failed);
      }
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.memory(
            bytes,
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
    final displayName = (widget.name ?? '').trim().isNotEmpty
        ? widget.name!.trim()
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
            onPressed: _opening ? null : () => _open(isAr),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(isAr ? 'عرض' : 'View'),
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

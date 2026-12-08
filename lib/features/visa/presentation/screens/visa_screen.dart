import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  bool get _hasPending => _applications.any((a) => a.isPending);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.visaTitle)),
      body: RefreshIndicator(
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
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                ),
              )
            else if (_failed)
              Column(
                children: [
                  Text(l10n.visaLoadFailed, textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  AppButton(
                    onPressed: _load,
                    variant: AppButtonVariant.secondary,
                    child: Text(l10n.retry),
                  ),
                ],
              )
            else if (_applications.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  l10n.visaNoApplications,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.uiMuted),
                ),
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

String visaStatusLabel(AppLocalizations l10n, VisaApplication application) =>
    switch (application.status) {
      'approved' => l10n.visaStatusApproved,
      'rejected' => l10n.visaStatusRejected,
      _ => l10n.visaStatusPending,
    };

Color visaStatusColor(VisaApplication application) =>
    switch (application.status) {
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

  const VisaApplicationCard({
    super.key,
    required this.application,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = visaStatusColor(application);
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
          if (application.isRejected && application.reviewNote != null) ...[
            const SizedBox(height: 8),
            Text(
              l10n.visaRejectedReason(application.reviewNote!),
              style: const TextStyle(color: AppColors.accentRed, fontSize: 12),
            ),
          ],
          if (application.isApproved) ...[
            const Divider(height: 22),
            Text('${l10n.visaNumber}: ${application.visaNumber ?? '—'}',
                style: TextStyle(
                  color: context.uiInk,
                  fontWeight: FontWeight.w700,
                )),
            const SizedBox(height: 2),
            Text(
              l10n.visaValidity(
                visaDate(context, application.validFrom),
                visaDate(context, application.validUntil),
              ),
              style: muted,
            ),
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
        color: AppColors.primarySurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.sim_card_rounded, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.visaSimTitle,
                  style: const TextStyle(
                    color: AppColors.primary,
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
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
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
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
          // The code is Latin letters and digits: keep it left-to-right.
          Directionality(
            textDirection: TextDirection.ltr,
            child: SelectableText(
              code,
              key: const ValueKey('visa-sim-code'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.primary,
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
            style:
                const TextStyle(color: AppColors.textSecondary, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

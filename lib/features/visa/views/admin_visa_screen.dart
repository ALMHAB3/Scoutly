import 'package:flutter/material.dart';

import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import '../../../core/services/api_result.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/visa_application.dart';
import '../view_models/admin_visa_view_model.dart';
import 'widgets/admin_visa_dialogs.dart';
import 'widgets/visa_application_card.dart';

/// Admin review of Libyan visa applications:
/// 1. Forward pending applications to the Ministry.
/// 2. Upload the Ministry's official approval document (and optional visa number),
///    or record a rejection with a reason.
class AdminVisaScreen extends StatefulWidget {
  const AdminVisaScreen({
    super.key,
    this.create = AdminVisaViewModel.new,
    this.embedded = false,
  });

  final AdminVisaViewModel Function() create;

  /// Shown inside another screen, without a bar of its own.
  final bool embedded;

  @override
  State<AdminVisaScreen> createState() => _AdminVisaScreenState();
}

class _AdminVisaScreenState extends State<AdminVisaScreen>
    with NoScreenshotMixin {
  Future<void> _sendToMinistry(
      AdminVisaViewModel visas, VisaApplication application) async {
    final reference = await showDialog<String>(
        context: context, builder: (_) => const MinistryReferenceDialog());
    if (reference == null) return;
    _report(await visas.sendToMinistry(application.id, reference));
  }

  Future<void> _approve(
      AdminVisaViewModel visas, VisaApplication application) async {
    final approval = await showDialog<VisaApproval>(
      context: context,
      builder: (_) => UploadApprovalDialog(create: visas.newApproval),
    );
    if (approval == null) return;
    _report(await visas.approve(
      application.id,
      visaNumber: approval.visaNumber,
      document: approval.document,
    ));
  }

  Future<void> _reject(
      AdminVisaViewModel visas, VisaApplication application) async {
    final reason = await showDialog<String>(
        context: context, builder: (_) => const RejectVisaDialog());
    if (reason == null) return;
    _report(await visas.reject(application.id, reason));
  }

  void _report(ApiResult<VisaApplication> result) {
    if (result.data != null || !mounted) return;
    AppSnackbar.error(context,
        result.errorMessage ?? AppLocalizations.of(context).genericError);
  }

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => widget.create()..reload(),
        builder: _page,
      );

  Widget _page(BuildContext context, AdminVisaViewModel visas) {
    final l10n = AppLocalizations.of(context);
    final applications = visas.items ?? const [];
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: widget.embedded ? null : AppBar(title: Text(l10n.visaAdminTitle)),
      body: visas.isReading
          ? const Center(child: ScoutlyLoadingIndicator())
          : ScoutlyRefreshIndicator(
              onRefresh: visas.refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (visas.error != null)
                    AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: l10n.visaLoadFailed,
                      isError: true,
                      actions: [
                        AppButton.label(
                          text: l10n.retry,
                          expand: false,
                          onPressed: visas.reload,
                        ),
                      ],
                    )
                  else if (applications.isEmpty)
                    AppEmptyState(
                      icon: Icons.assignment_outlined,
                      title: l10n.visaAdminEmpty,
                    )
                  else
                    for (final application in applications) ...[
                      VisaApplicationCard(
                        application: application,
                        visas: visas,
                        actions: application.isUnderReview
                            ? _ReviewDetails(
                                application: application,
                                busy: visas.isBusy(application.id),
                                onSubmitToMinistry: () =>
                                    _sendToMinistry(visas, application),
                                onUploadApproval: () =>
                                    _approve(visas, application),
                                onReject: () => _reject(visas, application),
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
        Text('${application.email} · \u2066${application.phone}\u2069',
            style: muted),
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

import 'package:flutter/material.dart';

import '../../../../core/services/api_result.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/visa_application.dart';
import 'visa_screen.dart';
import '../../../../core/security/no_screenshot_mixin.dart';

typedef VisaReviewer = Future<ApiResult<VisaApplication>> Function(
  int id, {
  required bool approve,
  String? note,
});

/// Admin review of Libyan visa applications: approve (issues the visa and
/// the SIM code) or reject with an optional reason.
class AdminVisaScreen extends StatefulWidget {
  final VisaApplicationsLoader? loader;
  final VisaReviewer? reviewer;

  /// Shown inside another screen, without a bar of its own.
  final bool embedded;

  const AdminVisaScreen({
    super.key,
    this.loader,
    this.reviewer,
    this.embedded = false,
  });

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

  Future<void> _review(VisaApplication application, bool approve) async {
    String? note;
    if (!approve) {
      note = await _askReason();
      if (note == null || !mounted) return;
    }
    setState(() => _busyId = application.id);
    final review = widget.reviewer ?? ApiService.instance.reviewVisaApplication;
    final result = await review(application.id, approve: approve, note: note);
    if (!mounted) return;
    setState(() => _busyId = null);
    if (result.isFailure || result.data == null) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).genericError);
      return;
    }
    setState(() {
      _applications = [
        for (final a in _applications)
          a.id == application.id ? result.data! : a,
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
          ? Center(child: CircularProgressIndicator(color: context.uiPrimary))
          : RefreshIndicator(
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
                        actions: application.isPending
                            ? _ReviewDetails(
                                application: application,
                                busy: _busyId == application.id,
                                onApprove: () => _review(application, true),
                                onReject: () => _review(application, false),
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
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _ReviewDetails({
    required this.application,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
              child: AppButton(
                key: ValueKey('visa-approve-${application.id}'),
                onPressed: busy ? null : onApprove,
                loading: busy,
                child: Text(l10n.visaApprove),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

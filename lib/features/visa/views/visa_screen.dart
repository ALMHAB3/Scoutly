import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/visa_application.dart';
import '../view_models/visa_view_model.dart';
import 'visa_apply_screen.dart';
import 'widgets/visa_application_card.dart';

/// Libya visa hub: the traveler's applications, the issued visa and the
/// prepaid SIM (calls + internet) code that comes with an approved visa.
class VisaScreen extends StatefulWidget {
  const VisaScreen({super.key, this.create = VisaViewModel.new});

  final VisaViewModel Function() create;

  @override
  State<VisaScreen> createState() => _VisaScreenState();
}

class _VisaScreenState extends State<VisaScreen> with NoScreenshotMixin {
  Future<void> _apply(VisaViewModel visas) async {
    final submitted = await Navigator.of(context).push<VisaApplication>(
        MaterialPageRoute(builder: (_) => const VisaApplyScreen()));
    if (submitted == null || !mounted) return;
    AppSnackbar.success(context, AppLocalizations.of(context).visaSubmitted);
    await visas.reload();
  }

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => widget.create()..reload(),
        builder: _page,
      );

  Widget _page(BuildContext context, VisaViewModel visas) {
    final l10n = AppLocalizations.of(context);
    final applications = visas.items ?? const [];
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.visaTitle)),
      body: ScoutlyRefreshIndicator(
        onRefresh: visas.refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _IntroCard(text: l10n.visaIntro),
            const SizedBox(height: 14),
            AppButton.icon(
              key: const ValueKey('visa-apply'),
              onPressed: visas.canApply ? () => _apply(visas) : null,
              icon: const Icon(Icons.assignment_ind_outlined),
              label: Text(l10n.visaApply),
            ),
            const SizedBox(height: 18),
            if (visas.isReading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: ScoutlyLoadingIndicator()),
              )
            else if (visas.error != null)
              AppEmptyState(
                icon: Icons.cloud_off_rounded,
                title: l10n.visaLoadFailed,
                isError: true,
                actions: [
                  AppButton.label(
                    text: l10n.retry,
                    expand: false,
                    variant: AppButtonVariant.secondary,
                    onPressed: visas.reload,
                  ),
                ],
              )
            else if (applications.isEmpty)
              AppEmptyState(
                icon: Icons.assignment_outlined,
                title: l10n.visaNoApplications,
              )
            else
              for (final application in applications) ...[
                VisaApplicationCard(application: application, visas: visas),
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

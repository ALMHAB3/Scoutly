import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/services/api_result.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/legacy_attraction_review_model.dart';
import '../view_models/admin_partners_view_model.dart';
import '../view_models/legacy_review_view_model.dart';
import 'widgets/add_partner_dialog.dart';
import 'widgets/legacy_review_dialog.dart';
import 'widgets/partner_cards.dart';
import 'widgets/reloadable.dart';

/// The partner companies, and the old attraction accounts to close.
class AdminPartnersTab extends StatefulWidget {
  const AdminPartnersTab({super.key, this.create = AdminPartnersViewModel.new});

  final AdminPartnersViewModel Function() create;

  @override
  State<AdminPartnersTab> createState() => _AdminPartnersTabState();
}

class _AdminPartnersTabState extends State<AdminPartnersTab>
    with Reloadable<AdminPartnersTab> {
  late final _partners = widget.create();

  @override
  void initState() {
    super.initState();
    _partners.reload();
  }

  @override
  void dispose() {
    _partners.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() => _partners.reload();

  void _report(ApiResult<Object?> result, String success) {
    if (!mounted) return;
    if (result.isFailure) {
      AppSnackbar.error(context,
          result.errorMessage ?? AppLocalizations.of(context).genericError);
    } else {
      AppSnackbar.success(context, success);
    }
  }

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    final partner = await showDialog<NewPartner>(
        context: context, builder: (_) => const AddPartnerDialog());
    if (partner == null || !mounted) return;
    final result = await _partners.add(
      name: partner.name,
      email: partner.email,
      serviceType: partner.serviceType,
    );
    _report(result, l10n.adminPartnerAdded);
  }

  Future<void> _disable(AdminPartner partner) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.adminDisablePartner),
        content: Text(l10n.adminDisablePartnerConfirmation),
        actions: [
          AppButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
            variant: AppButtonVariant.text,
          ),
          AppButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.adminDisablePartner),
            expand: false,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _report(await _partners.disable(partner.id), l10n.adminPartnerDisabled);
  }

  Future<void> _activate(AdminPartner partner) async {
    final l10n = AppLocalizations.of(context);
    _report(await _partners.activate(partner.id), l10n.adminPartnerRestored);
  }

  Future<void> _review(LegacyAttractionPartner partner) async {
    final l10n = AppLocalizations.of(context);
    final places = await _partners.places();
    if (!mounted) return;
    if (places.data == null) {
      AppSnackbar.error(context, places.errorMessage ?? l10n.genericError);
      return;
    }
    final decisions = await showDialog<List<Map<String, dynamic>>>(
      context: context,
      builder: (_) => LegacyReviewDialog(
        create: () => LegacyReviewViewModel(partner),
        places: places.data!,
      ),
    );
    if (decisions == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.adminLegacyAttractionConfirmTitle),
        content: Text(l10n.adminLegacyAttractionConfirmBody),
        actions: [
          AppButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel),
            variant: AppButtonVariant.text,
          ),
          AppButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.adminLegacyAttractionApproveRetire),
            expand: false,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _report(await _partners.retire(partner.id, decisions),
        l10n.adminLegacyAttractionReviewSaved);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _partners,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasNone = _partners.items?.isEmpty ?? true;
    if (_partners.isReading && hasNone) {
      return const Center(
        child: ScoutlyLoadingIndicator(),
      );
    }
    if (_partners.error case final error? when hasNone) {
      return ScoutlyRefreshIndicator(
        onRefresh: _partners.refresh,
        child: PullableState(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                AppButton.icon(
                  onPressed: reload,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(l10n.adminRefresh),
                  expand: false,
                ),
              ],
            ),
          ),
        ),
      );
    }
    final partners = _partners.listed;
    final legacy = _partners.legacy;
    final legacyError = _partners.legacyError;
    final isSaving = _partners.isSaving;
    return ScoutlyRefreshIndicator(
      onRefresh: _partners.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppButton.icon(
              onPressed: isSaving || _partners.isReading ? null : _add,
              icon: isSaving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: ScoutlyLoadingIndicator(color: AppColors.white),
                    )
                  : const Icon(Icons.person_add_alt_1_rounded),
              label: Text(l10n.adminAddPartner),
              expand: false,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            l10n.adminLegacyAttractionReviewTitle,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (legacyError != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline_rounded),
                title: Text(legacyError),
                trailing: IconButton(
                  tooltip: l10n.refresh,
                  onPressed: reload,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
            ),
          if (legacy.isEmpty && legacyError == null)
            PartnerEmptyState(text: l10n.adminNoPartners),
          for (final partner in legacy)
            LegacyAttractionCard(
              partner: partner,
              saving: isSaving,
              onReview: partner.isReviewed || isSaving
                  ? null
                  : () => _review(partner),
            ),
          const SizedBox(height: 20),
          Text(
            l10n.adminPartners,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (partners.isEmpty && legacy.isEmpty)
            PartnerEmptyState(text: l10n.adminNoPartners),
          for (final partner in partners)
            PartnerCard(
              partner: partner,
              serviceLabel: _serviceLabel(partner.serviceType, l10n),
              statusActionLabel: partner.isActive
                  ? l10n.adminDisablePartner
                  : l10n.adminRestorePartner,
              onStatusAction: isSaving || _partners.isReading
                  ? null
                  : () =>
                      partner.isActive ? _disable(partner) : _activate(partner),
            ),
        ],
      ),
    );
  }

  String _serviceLabel(String type, AppLocalizations l10n) => switch (type) {
        'airline' => l10n.adminServiceAirline,
        'hotel' => l10n.adminServiceHotel,
        'car' => l10n.adminServiceCar,
        'attraction' => l10n.adminServiceAttraction,
        'transfer' => l10n.adminServiceTransfer,
        'travel' => l10n.adminServiceTravel,
        _ => type,
      };
}

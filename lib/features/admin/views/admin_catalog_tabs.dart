import 'package:flutter/material.dart';

import '../../../core/services/api_result.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/attraction_model.dart';
import '../../../models/travel_package_model.dart';
import '../view_models/admin_catalog_view_models.dart';
import '../view_models/announcement_view_models.dart';
import '../view_models/catalog_editor_view_models.dart';
import 'widgets/announcement_editor.dart';
import 'widgets/catalog_cards.dart';
import 'widgets/catalog_editor.dart';
import 'widgets/offer_templates_sheet.dart';
import 'widgets/reloadable.dart';

/// The offers customers can ask for.
class AdminOffersTab extends StatefulWidget {
  const AdminOffersTab({super.key, this.create = AdminOffersViewModel.new});

  final AdminOffersViewModel Function() create;

  @override
  State<AdminOffersTab> createState() => _AdminOffersTabState();
}

class _AdminOffersTabState
    extends _CatalogTabState<AdminOffersTab, TravelPackage> {
  @override
  late final AdminOffersViewModel _catalog = widget.create();

  /// A ready program with a starting hotel price: the admin adds the flight
  /// and can change the price in the editor before it is saved.
  Future<void> _useTemplate() async {
    final templates = await _catalog.templates();
    if (!mounted) return;
    final template = await showOfferTemplates(
      context,
      templates,
      existingTitles: {for (final offer in _catalog.items!) offer.title},
    );
    if (template != null && mounted) await _edit(template: template);
  }

  Future<void> _edit({TravelPackage? offer, TravelPackage? template}) => _save(
        () => OfferEditorViewModel(
          offer: offer,
          template: template,
          flights: _catalog.flights,
        ),
        id: offer?.id,
      );

  /// Starts an announcement that opens the offer; a second tap edits it.
  Future<void> _announce(TravelPackage offer) async {
    final result = await _catalog.announcementOf(offer);
    if (!mounted) return;
    if (result.isFailure) return _showError(result);
    final saved = await showAnnouncementEditor(
        context, () => AnnouncementEditorViewModel(item: result.data!));
    if (saved && mounted) await _catalog.reload();
  }

  @override
  String _addLabel(AppLocalizations l10n) => l10n.adminAddOffer;

  @override
  IconData get _emptyIcon => Icons.local_offer_outlined;

  @override
  Future<void> _add() => _edit();

  @override
  List<Widget> _extraActions(AppLocalizations l10n) => [
        AppButton.icon(
          onPressed: _useTemplate,
          icon: const Icon(Icons.auto_awesome_motion_rounded),
          label: Text(l10n.adminOfferTemplates),
          variant: AppButtonVariant.secondary,
          expand: false,
        ),
      ];

  @override
  Widget _card(TravelPackage entry) => OfferCard(
        offer: entry,
        onAnnounce: () => _announce(entry),
        onEdit: () => _edit(offer: entry),
        onDelete: () => _delete(entry.id),
      );
}

/// Landmarks shown with the places to visit.
class AdminMonumentsTab extends StatefulWidget {
  const AdminMonumentsTab({
    super.key,
    this.create = AdminMonumentsViewModel.new,
  });

  final AdminMonumentsViewModel Function() create;

  @override
  State<AdminMonumentsTab> createState() => _AdminMonumentsTabState();
}

class _AdminMonumentsTabState
    extends _CatalogTabState<AdminMonumentsTab, AttractionModel> {
  @override
  late final AdminMonumentsViewModel _catalog = widget.create();

  Future<void> _edit([AttractionModel? monument]) =>
      _save(() => MonumentEditorViewModel(monument: monument),
          id: monument?.id);

  @override
  String _addLabel(AppLocalizations l10n) => l10n.adminAddMonument;

  @override
  IconData get _emptyIcon => Icons.account_balance_outlined;

  @override
  Future<void> _add() => _edit();

  @override
  Widget _card(AttractionModel entry) => MonumentCard(
        monument: entry,
        onEdit: () => _edit(entry),
        onDelete: () => _delete(entry.id),
      );
}

/// What both catalog tabs have in common: the list, adding and deleting.
abstract class _CatalogTabState<W extends StatefulWidget, T> extends State<W>
    with Reloadable<W> {
  AdminCatalogViewModel<T> get _catalog;
  String _addLabel(AppLocalizations l10n);
  IconData get _emptyIcon;
  Future<void> _add();
  List<Widget> _extraActions(AppLocalizations l10n) => const [];
  Widget _card(T entry);

  @override
  void initState() {
    super.initState();
    _catalog.reload();
  }

  @override
  void dispose() {
    _catalog.dispose();
    super.dispose();
  }

  @override
  Future<void> reload() => _catalog.reload();

  Future<void> _save(CatalogEditorViewModel<T> Function() create,
      {String? id}) async {
    final entry = await showDialog<T>(
      context: context,
      builder: (_) => CatalogEditor<T>(create: create),
    );
    if (entry == null || !mounted) return;
    final result = await _catalog.save(entry, id: id);
    if (!mounted) return;
    if (result.isFailure) return _showError(result);
    AppSnackbar.success(
        context, AppLocalizations.of(context).adminCatalogSaved);
  }

  Future<void> _delete(String id) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.adminDeleteCatalogEntry),
        content: Text(l10n.adminDeleteConfirmation),
        actions: [
          AppButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.partnerCancel),
            variant: AppButtonVariant.text,
          ),
          AppButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.adminDelete),
            expand: false,
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = await _catalog.delete(id);
    if (!mounted) return;
    if (result.isFailure) return _showError(result);
    AppSnackbar.success(context, l10n.adminCatalogDeleted);
  }

  void _showError(ApiResult<Object?> result) => AppSnackbar.error(context,
      result.errorMessage ?? AppLocalizations.of(context).genericError);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _catalog,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_catalog.isReading) {
      return const Center(child: ScoutlyLoadingIndicator());
    }
    if (_catalog.error case final error?) {
      return ScoutlyRefreshIndicator(
        onRefresh: _catalog.refresh,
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

    final entries = _catalog.items ?? const [];
    return ScoutlyRefreshIndicator(
      onRefresh: _catalog.refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                ..._extraActions(l10n),
                AppButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.add_rounded),
                  label: Text(_addLabel(l10n)),
                  expand: false,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (entries.isEmpty)
            CatalogEmpty(label: l10n.adminCatalogEmpty, icon: _emptyIcon),
          for (final entry in entries) _card(entry),
        ],
      ),
    );
  }
}

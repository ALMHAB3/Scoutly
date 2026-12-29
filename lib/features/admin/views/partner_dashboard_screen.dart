import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_logo.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/partner_dashboard_model.dart';
import '../view_models/partner_dashboard_view_model.dart';
import '../view_models/partner_listing_form_view_model.dart';
import 'widgets/confirm_logout.dart';
import 'widgets/dashboard_side_navigation.dart';
import 'widgets/partner_customers_view.dart';
import 'widgets/partner_listing_card.dart';
import 'widgets/partner_listing_form.dart';
import 'widgets/partner_overview_view.dart';
import 'widgets/partner_panel.dart';
import 'widgets/partner_reservation_tile.dart';

/// Where a partner company looks after its listings and bookings.
class PartnerDashboardScreen extends StatefulWidget {
  const PartnerDashboardScreen({
    super.key,
    this.create = PartnerDashboardViewModel.new,
    this.createForm = PartnerListingFormViewModel.new,
  });

  final PartnerDashboardViewModel Function() create;
  final PartnerListingFormViewModel Function({
    required String type,
    PartnerListing? existing,
  }) createForm;

  @override
  State<PartnerDashboardScreen> createState() => _PartnerDashboardScreenState();
}

class _PartnerDashboardScreenState extends State<PartnerDashboardScreen> {
  late final _dashboard = widget.create();

  @override
  void initState() {
    super.initState();
    _dashboard.load();
  }

  @override
  void dispose() {
    _dashboard.dispose();
    super.dispose();
  }

  Future<void> _edit([PartnerListing? existing]) async {
    final listing = await showDialog<PartnerListing>(
      context: context,
      builder: (_) => PartnerListingForm(
        create: () =>
            widget.createForm(type: _dashboard.listingType, existing: existing),
      ),
    );
    if (listing == null || !mounted) return;
    final result = await _dashboard.save(listing);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    if (result.isFailure) {
      AppSnackbar.error(
          context, result.errorMessage ?? l10n.partnerListingSaveFailed);
    } else {
      AppSnackbar.success(context, l10n.partnerListingSaved);
    }
  }

  Future<void> _toggle(PartnerListing listing) async {
    final result = await _dashboard.toggle(listing);
    if (result.isSuccess || !mounted) return;
    AppSnackbar.error(
        context,
        result.errorMessage ??
            AppLocalizations.of(context).partnerListingSaveFailed);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _dashboard,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (!_dashboard.isPartner) {
      return Scaffold(body: Center(child: Text(l10n.adminNoAccess)));
    }

    return LayoutBuilder(builder: (context, constraints) {
      final isWide = constraints.maxWidth >= 900;
      return Scaffold(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? AppColors.darkBackground
            : context.uiPageBackground,
        bottomNavigationBar: isWide ? null : _mobileNavigation(l10n),
        body: SafeArea(
          child: Row(
            children: [
              if (isWide)
                DashboardSideNavigation(
                  subtitle: l10n.partnerWorkspaceLabel,
                  sections: _sections(l10n),
                  selected: _dashboard.section,
                  onSelected: _dashboard.select,
                  footer: _avatar(context),
                ),
              Expanded(
                child: Column(
                  children: [
                    _topBar(l10n, isWide),
                    Expanded(
                      child: ScoutlyRefreshIndicator(
                        onRefresh: _dashboard.refresh,
                        child: _content(l10n, isWide),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  List<DashboardSection<PartnerSection>> _sections(AppLocalizations l10n) => [
        for (final section in PartnerSection.values)
          (
            value: section,
            label: _sectionTitle(l10n, section),
            icon: switch (section) {
              PartnerSection.overview => Icons.space_dashboard_outlined,
              PartnerSection.listings => Icons.inventory_2_outlined,
              PartnerSection.reservations => Icons.book_online_outlined,
              PartnerSection.customers => Icons.people_outline_rounded,
            }
          ),
      ];

  Widget _mobileNavigation(AppLocalizations l10n) => NavigationBar(
        selectedIndex: _dashboard.section.index,
        onDestinationSelected: (index) =>
            _dashboard.select(PartnerSection.values[index]),
        destinations: [
          for (final section in _sections(l10n))
            NavigationDestination(
                icon: Icon(section.icon), label: section.label),
        ],
      );

  Widget _avatar(BuildContext context) {
    final name = _dashboard.name;
    return CircleAvatar(
      radius: 18,
      backgroundColor: context.uiTint,
      child: Text(name.isEmpty ? 'Z' : name[0].toUpperCase(),
          style:
              TextStyle(color: context.uiPrimary, fontWeight: FontWeight.w800)),
    );
  }

  Widget _topBar(AppLocalizations l10n, bool isWide) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 72,
      padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 18),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : context.uiSurface,
        border: Border(
          bottom: BorderSide(
              color: isDark ? AppColors.darkBorder : context.uiBorder),
        ),
      ),
      child: Row(
        children: [
          if (!isWide) ...[
            const AppLogo(size: 44),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_sectionTitle(l10n, _dashboard.section),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
                if (isWide)
                  Text('${l10n.partnerWelcome}, ${_dashboard.name}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          IconButton(
              tooltip: l10n.adminRefresh,
              onPressed: _dashboard.isLoading ? null : _dashboard.refresh,
              icon: const Icon(Icons.refresh_rounded)),
          IconButton(
            tooltip: l10n.logout,
            onPressed: () => confirmLogout(context),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
    );
  }

  String _sectionTitle(AppLocalizations l10n, PartnerSection section) =>
      switch (section) {
        PartnerSection.overview => l10n.partnerOverview,
        PartnerSection.listings => l10n.partnerListings,
        PartnerSection.reservations => l10n.partnerReservations,
        PartnerSection.customers => l10n.partnerCustomers,
      };

  Widget _content(AppLocalizations l10n, bool isWide) {
    if (_dashboard.isLoading && _dashboard.overview == null) {
      return const Center(child: ScoutlyLoadingIndicator());
    }
    if (_dashboard.isLoadingSection && _dashboard.overview != null) {
      return const Center(child: ScoutlyLoadingIndicator());
    }
    final overview = _dashboard.overview;
    if (_dashboard.hasFailed || overview == null) {
      return _errorState(l10n.partnerLoadFailed);
    }
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(isWide ? 32 : 18, 24, isWide ? 32 : 18, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: switch (_dashboard.section) {
            PartnerSection.overview =>
              PartnerOverviewView(data: overview, isWide: isWide),
            PartnerSection.listings => _listingsView(l10n, isWide),
            PartnerSection.reservations => _reservationsView(l10n),
            PartnerSection.customers => PartnerCustomersView(
                customers: _dashboard.customers, isWide: isWide),
          },
        ),
      ),
    );
  }

  Widget _errorState(String message) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            AppButton.icon(
              onPressed: _dashboard.refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(AppLocalizations.of(context).adminRefresh),
              expand: false,
            ),
          ],
        ),
      );

  Widget _listingsView(AppLocalizations l10n, bool isWide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: PartnerHeading(l10n.partnerManageListings)),
            const SizedBox(width: 12),
            AppButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.add_rounded),
              label: Text(l10n.partnerCreateListing),
              expand: false,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _serviceLabel(l10n),
          style:
              TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
        if (_dashboard.listings.isEmpty)
          PartnerEmptyPanel(l10n.partnerEmptyListings)
        else
          LayoutBuilder(builder: (context, constraints) {
            final columns = isWide ? 2 : 1;
            final width = (constraints.maxWidth - (columns - 1) * 14) / columns;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: _dashboard.listings
                  .map((listing) => SizedBox(
                        width: width,
                        child: PartnerListingCard(
                          listing: listing,
                          onEdit: () => _edit(listing),
                          onToggle: () => _toggle(listing),
                        ),
                      ))
                  .toList(),
            );
          }),
      ],
    );
  }

  String _serviceLabel(AppLocalizations l10n) =>
      switch (_dashboard.overview?.serviceType) {
        'airline' => l10n.partnerTypeFlight,
        'hotel' => l10n.partnerTypeHotel,
        'car' => l10n.partnerTypeCar,
        'transfer' => l10n.partnerTypeTransfer,
        'travel' => l10n.partnerTypePackage,
        _ => l10n.partnerServiceType,
      };

  Widget _reservationsView(AppLocalizations l10n) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PartnerHeading(l10n.partnerReservations),
          const SizedBox(height: 14),
          if (_dashboard.reservations.isEmpty)
            PartnerEmptyPanel(l10n.partnerNoReservations)
          else
            ..._dashboard.reservations
                .map((item) => PartnerReservationTile(reservation: item)),
        ],
      );
}

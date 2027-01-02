import 'package:flutter/material.dart';

import '../../../core/mvvm/view_model_builder.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../global_widgets/while_open.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../routes/app_routes.dart';
import '../../requests/views/admin_requests_screen.dart';
import '../view_models/admin_dashboard_view_model.dart';
import 'admin_announcements_tab.dart';
import 'admin_catalog_tabs.dart';
import 'admin_partners_tab.dart';
import 'widgets/admin_customer_tile.dart';
import 'widgets/admin_overview_view.dart';
import 'widgets/admin_panel.dart';
import 'widgets/admin_popularity_view.dart';
import 'widgets/admin_reservation_tile.dart';
import 'widgets/dashboard_side_navigation.dart';
import 'widgets/confirm_logout.dart';
import 'widgets/reloadable.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({
    super.key,
    this.create = AdminDashboardViewModel.new,
  });

  final AdminDashboardViewModel Function() create;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  /// The open tab of the partners or the offers section.
  final _tab = GlobalKey<Reloadable>();

  Future<void> _openRequests(AdminDashboardViewModel dashboard) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const AdminRequestsScreen()),
    );
    if (mounted) await _countRequests(dashboard);
  }

  /// Says so when customers sent new ones.
  Future<void> _countRequests(AdminDashboardViewModel dashboard) async {
    if (!await dashboard.countRequests() || !mounted) return;
    AppSnackbar.info(context, AppLocalizations.of(context).adminNewRequests);
  }

  Future<void> _refresh(AdminDashboardViewModel dashboard) async {
    await dashboard.refresh();
    await _tab.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) => ViewModelBuilder(
        create: () => widget.create()..load(),
        builder: _page,
      );

  Widget _page(BuildContext context, AdminDashboardViewModel dashboard) {
    final l10n = AppLocalizations.of(context);
    final admin = dashboard.admin;
    if (admin == null) return _AccessDenied(message: l10n.adminNoAccess);

    return WhileOpen(
      every: const Duration(minutes: 1),
      call: () => _countRequests(dashboard),
      child: _dashboard(l10n, dashboard, admin.name),
    );
  }

  Widget _dashboard(AppLocalizations l10n, AdminDashboardViewModel dashboard,
      String adminName) {
    return LayoutBuilder(builder: (context, constraints) {
      final isWide = constraints.maxWidth >= 900;
      return Scaffold(
        backgroundColor: context.uiPageBackground,
        bottomNavigationBar: isWide ? null : _mobileNavigation(l10n, dashboard),
        body: SafeArea(
          child: Row(
            children: [
              if (isWide)
                DashboardSideNavigation(
                  subtitle: l10n.adminWorkspaceLabel,
                  sections: _sections(l10n),
                  selected: dashboard.section,
                  onSelected: dashboard.select,
                  footer: _AdminIdentity(name: adminName),
                ),
              Expanded(
                child: Column(
                  children: [
                    _topBar(l10n, dashboard, isWide),
                    Expanded(
                      child: dashboard.section == AdminSection.partners ||
                              dashboard.section == AdminSection.offers
                          ? _managementContent(dashboard)
                          : ScoutlyRefreshIndicator(
                              onRefresh: () async {
                                await _refresh(dashboard);
                                // The page itself says when it failed.
                                return true;
                              },
                              child: _content(l10n, dashboard, isWide),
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

  List<DashboardSection<AdminSection>> _sections(AppLocalizations l10n) => [
        for (final section in AdminSection.values)
          (
            value: section,
            label: _sectionTitle(l10n, section),
            icon: switch (section) {
              AdminSection.overview => Icons.space_dashboard_outlined,
              AdminSection.popularity => Icons.insights_outlined,
              AdminSection.partners => Icons.business_outlined,
              AdminSection.offers => Icons.local_offer_outlined,
              AdminSection.reservations => Icons.book_online_outlined,
              AdminSection.customers => Icons.people_outline_rounded,
            }
          ),
      ];

  Widget _mobileNavigation(
          AppLocalizations l10n, AdminDashboardViewModel dashboard) =>
      NavigationBar(
        selectedIndex: dashboard.section.index,
        onDestinationSelected: (value) =>
            dashboard.select(AdminSection.values[value]),
        destinations: [
          for (final section in _sections(l10n))
            NavigationDestination(
                icon: Icon(section.icon), label: section.label),
        ],
      );

  Widget _topBar(
      AppLocalizations l10n, AdminDashboardViewModel dashboard, bool isWide) {
    final name = dashboard.admin!.name;
    return Container(
      height: 72,
      padding: EdgeInsets.symmetric(horizontal: isWide ? 32 : 18),
      decoration: BoxDecoration(
        color: context.uiSurface,
        border: Border(
          bottom: BorderSide(
            color: context.uiBorder,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _sectionTitle(l10n, dashboard.section),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                if (isWide)
                  Text(
                    '${l10n.adminWelcome}, $name',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('admin-requests'),
            tooltip: l10n.adminRequestsTitle,
            onPressed: () => _openRequests(dashboard),
            icon: Badge.count(
              count: dashboard.pendingRequests,
              isLabelVisible: dashboard.pendingRequests > 0,
              child: const Icon(Icons.assignment_ind_outlined),
            ),
          ),
          IconButton(
            tooltip: l10n.adminRefresh,
            onPressed: dashboard.isLoading ? null : () => _refresh(dashboard),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: l10n.logout,
            onPressed: () => confirmLogout(context),
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 4),
          CircleAvatar(
            radius: 18,
            backgroundColor: context.uiTint,
            child: Text(
              name.isEmpty ? 'Z' : name[0].toUpperCase(),
              style: TextStyle(
                  color: context.uiPrimary, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  String _sectionTitle(AppLocalizations l10n, AdminSection section) =>
      switch (section) {
        AdminSection.overview => l10n.adminOverview,
        AdminSection.popularity => l10n.adminPopularity,
        AdminSection.partners => l10n.adminPartners,
        AdminSection.offers => l10n.adminCatalog,
        AdminSection.reservations => l10n.adminReservations,
        AdminSection.customers => l10n.adminCustomers,
      };

  Widget _managementContent(AdminDashboardViewModel dashboard) => LayoutBuilder(
        builder: (context, constraints) => Center(
          child: SizedBox(
            width: constraints.maxWidth > 1320 ? 1320 : constraints.maxWidth,
            height: constraints.maxHeight,
            child: dashboard.section == AdminSection.partners
                ? AdminPartnersTab(key: _tab)
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SegmentedButton<AdminCatalogKind>(
                              segments: [
                                ButtonSegment(
                                  value: AdminCatalogKind.monuments,
                                  icon: const Icon(Icons.place_outlined),
                                  label: Text(
                                      AppLocalizations.of(context).adminPlaces),
                                ),
                                ButtonSegment(
                                  value: AdminCatalogKind.offers,
                                  icon: const Icon(Icons.local_offer_outlined),
                                  label: Text(
                                      AppLocalizations.of(context).adminOffers),
                                ),
                                ButtonSegment(
                                  value: AdminCatalogKind.announcements,
                                  icon: const Icon(Icons.campaign_outlined),
                                  label: Text(AppLocalizations.of(context)
                                      .adminAnnouncements),
                                ),
                              ],
                              selected: {dashboard.catalogKind},
                              onSelectionChanged: (selection) {
                                dashboard.catalogKind = selection.first;
                              },
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: switch (dashboard.catalogKind) {
                          AdminCatalogKind.monuments =>
                            AdminMonumentsTab(key: _tab),
                          AdminCatalogKind.offers => AdminOffersTab(key: _tab),
                          AdminCatalogKind.announcements =>
                            AdminAnnouncementsTab(key: _tab),
                        },
                      ),
                    ],
                  ),
          ),
        ),
      );

  Widget _content(
      AppLocalizations l10n, AdminDashboardViewModel dashboard, bool isWide) {
    final overview = dashboard.overview;
    if ((dashboard.isLoading && overview == null) ||
        (dashboard.error == null && dashboard.isLoadingSection)) {
      return const Center(child: ScoutlyLoadingIndicator());
    }
    if (dashboard.error != null) {
      return PullableState(
        child: _ErrorState(
          message: overview == null && dashboard.accessDenied
              ? l10n.adminNoAccess
              : l10n.adminLoadFailed,
          onRetry: () => _refresh(dashboard),
        ),
      );
    }

    final horizontalPadding = isWide ? 32.0 : 18.0;
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding:
          EdgeInsets.fromLTRB(horizontalPadding, 24, horizontalPadding, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1320),
          child: switch (dashboard.section) {
            AdminSection.popularity => AdminPopularityView(
                popularity: dashboard.popularity ??
                    const AdminAttractionPopularity(places: [], countries: []),
              ),
            AdminSection.reservations =>
              _reservationsView(l10n, dashboard.reservations),
            AdminSection.customers => _customersView(l10n, dashboard, isWide),
            _ => overview == null
                ? const SizedBox.shrink()
                : AdminOverviewView(
                    data: overview,
                    isWide: isWide,
                    onShowReservations: () =>
                        dashboard.select(AdminSection.reservations),
                  ),
          },
        ),
      ),
    );
  }

  Widget _reservationsView(
      AppLocalizations l10n, List<AdminReservation> reservations) {
    return AdminPanel(
      title: l10n.adminReservations,
      child: reservations.isEmpty
          ? AdminEmptyText(l10n.adminNoReservations)
          : Column(
              children: reservations
                  .map((item) => AdminReservationTile(
                        reservation: item,
                        detailed: true,
                      ))
                  .toList(),
            ),
    );
  }

  Widget _customersView(
      AppLocalizations l10n, AdminDashboardViewModel dashboard, bool isWide) {
    final customers = dashboard.customers;
    return AdminPanel(
      title: l10n.adminCustomers,
      trailing: SizedBox(
        width: isWide ? 260 : 180,
        height: 42,
        child: TextField(
          onChanged: (value) => dashboard.customerQuery = value,
          decoration: InputDecoration(
            hintText: l10n.adminSearchCustomers,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            contentPadding: EdgeInsets.zero,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: context.uiBorder,
              ),
            ),
          ),
        ),
      ),
      child: customers.isEmpty
          ? AdminEmptyText(l10n.adminNoCustomers)
          : Column(
              children: customers
                  .map((customer) => AdminCustomerTile(customer: customer))
                  .toList(),
            ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_outlined,
                  color: context.uiWarning, size: 42),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              AppButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(AppLocalizations.of(context).adminRefresh),
                expand: false,
              ),
            ],
          ),
        ),
      );
}

class _AccessDenied extends StatelessWidget {
  final String message;

  const _AccessDenied({required this.message});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline_rounded,
                      color: context.uiWarning, size: 48),
                  const SizedBox(height: 14),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  AppButton(
                    onPressed: () =>
                        Navigator.pushReplacementNamed(context, AppRoutes.home),
                    child: Text(AppLocalizations.of(context).adminBackToApp),
                    expand: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class _AdminIdentity extends StatelessWidget {
  final String name;

  const _AdminIdentity({required this.name});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 17,
          backgroundColor: context.uiTint,
          child: Text(
            name.isEmpty ? 'Z' : name[0].toUpperCase(),
            style: TextStyle(
                color: context.uiPrimary, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_logo.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/admin_dashboard_view_model.dart';

/// The sections beside the page, on wide screens.
class AdminSideNavigation extends StatelessWidget {
  const AdminSideNavigation({
    super.key,
    required this.name,
    required this.selected,
    required this.onSelected,
  });

  /// The administrator's name.
  final String name;
  final AdminSection selected;
  final ValueChanged<AdminSection> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 248,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : context.uiSurface,
        border: Border(
          right: BorderSide(
            color: isDark ? AppColors.darkBorder : context.uiBorder,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppLogo(size: 48),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Scoutly',
                      style:
                          TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      l10n.adminWorkspaceLabel,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 36),
          _navItem(
            context,
            l10n.adminOverview,
            Icons.space_dashboard_outlined,
            AdminSection.overview,
          ),
          const SizedBox(height: 8),
          _navItem(
            context,
            l10n.adminPopularity,
            Icons.insights_outlined,
            AdminSection.popularity,
          ),
          const SizedBox(height: 8),
          _navItem(
            context,
            l10n.adminPartners,
            Icons.business_outlined,
            AdminSection.partners,
          ),
          const SizedBox(height: 8),
          _navItem(
            context,
            l10n.adminCatalog,
            Icons.local_offer_outlined,
            AdminSection.offers,
          ),
          const SizedBox(height: 8),
          _navItem(
            context,
            l10n.adminReservations,
            Icons.book_online_outlined,
            AdminSection.reservations,
          ),
          const SizedBox(height: 8),
          _navItem(
            context,
            l10n.adminCustomers,
            Icons.people_outline_rounded,
            AdminSection.customers,
          ),
          const Spacer(),
          Divider(color: isDark ? AppColors.darkBorder : context.uiBorder),
          _AdminIdentity(name: name),
        ],
      ),
    );
  }

  Widget _navItem(
      BuildContext context, String label, IconData icon, AdminSection section) {
    final selected = this.selected == section;
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.1)
          : AppColors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onSelected(section),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon,
                  size: 20,
                  color: selected
                      ? context.uiPrimary
                      : Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Text(
                label,
                style: TextStyle(
                  color: selected ? context.uiPrimary : null,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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

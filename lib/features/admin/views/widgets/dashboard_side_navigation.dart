import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/app_logo.dart';
import '../../../../global_widgets/ui/ui.dart';

/// A section of a dashboard, as its navigation shows it.
typedef DashboardSection<T> = ({T value, String label, IconData icon});

/// The sections beside the page, on wide screens.
class DashboardSideNavigation<T> extends StatelessWidget {
  const DashboardSideNavigation({
    super.key,
    required this.subtitle,
    required this.sections,
    required this.selected,
    required this.onSelected,
    required this.footer,
  });

  /// Whose dashboard it is.
  final String subtitle;
  final List<DashboardSection<T>> sections;
  final T selected;
  final ValueChanged<T> onSelected;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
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
                      subtitle,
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
          for (final (index, section) in sections.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            _navItem(context, section),
          ],
          const Spacer(),
          Divider(color: isDark ? AppColors.darkBorder : context.uiBorder),
          footer,
        ],
      ),
    );
  }

  Widget _navItem(BuildContext context, DashboardSection<T> section) {
    final selected = this.selected == section.value;
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.1)
          : AppColors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onSelected(section.value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(section.icon,
                  size: 20,
                  color: selected
                      ? context.uiPrimary
                      : Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Text(
                section.label,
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

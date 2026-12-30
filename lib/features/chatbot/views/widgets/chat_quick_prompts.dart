import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/services/currency_service.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// Questions to begin a talk with.
class ChatQuickPrompts extends StatelessWidget {
  const ChatQuickPrompts(
      {super.key, required this.onTap, required this.isLoading});

  /// Gets the whole question.
  final ValueChanged<String> onTap;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final budget = CurrencyService.instance.format(1000, locale: locale);
    final prompts = <(String, String)>[
      (l10n.chatQuickPromptGhadames, l10n.chatQuickPromptGhadamesText),
      (l10n.chatQuickPromptCheapest, l10n.chatQuickPromptCheapestText),
      (
        l10n.chatQuickPromptBudget(budget),
        l10n.chatQuickPromptBudgetText(budget)
      ),
    ];
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : context.uiSurface,
        border: Border(
            bottom: BorderSide(
                color: isDark ? AppColors.darkBorder : context.uiBorder)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: prompts.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: isLoading ? null : () => onTap(prompts[i].$2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: context.uiTint,
                borderRadius: BorderRadius.circular(20),
                border:
                    Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
              ),
              child: Opacity(
                opacity: isLoading ? 0.5 : 1,
                child: Text(prompts[i].$1,
                    style: TextStyle(
                        fontSize: 12,
                        color: context.uiPrimary,
                        fontWeight: FontWeight.w600)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

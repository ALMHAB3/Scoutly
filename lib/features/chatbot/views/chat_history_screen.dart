import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/mvvm/view_model_builder.dart';
import '../../../core/utils/date_time_utils.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/confirm_dialog.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/chat.dart';
import '../view_models/chat_history_view_model.dart';

/// The talks kept on this device; answers with the one the customer opens.
class ChatHistoryScreen extends StatelessWidget {
  const ChatHistoryScreen({super.key, this.create = ChatHistoryViewModel.new});

  final ChatHistoryViewModel Function() create;

  Future<void> _delete(BuildContext context, ChatHistoryViewModel viewModel,
      ChatSession session) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.chatDeleteTitle,
      message: l10n.chatDeleteMessage,
      isDanger: true,
    );
    if (!confirmed) return;
    await viewModel.delete(session);
    if (context.mounted) AppSnackbar.success(context, l10n.chatDeletedSuccess);
  }

  @override
  Widget build(BuildContext context) =>
      ViewModelBuilder(create: () => create()..load(), builder: _page);

  Widget _page(BuildContext context, ChatHistoryViewModel viewModel) {
    final l10n = AppLocalizations.of(context);
    final sessions = viewModel.sessions;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.chatHistoryTitle)),
      body: viewModel.isLoading
          ? const Center(child: ScoutlyLoadingIndicator())
          : ScoutlyRefreshIndicator(
              onRefresh: viewModel.refresh,
              child: sessions.isEmpty
                  ? PullableState(
                      child: AppEmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: l10n.noChatHistory,
                      body: l10n.noChatHistorySubtitle,
                      actions: [
                        AppButton.label(
                          text: l10n.newChat,
                          expand: false,
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ))
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: sessions.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, i) {
                        final session = sessions[i];
                        return Dismissible(
                          key: Key(session.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: AlignmentDirectional.centerEnd,
                            padding: const EdgeInsetsDirectional.only(end: 20),
                            decoration: BoxDecoration(
                              color: AppColors.accentRed.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(Icons.delete_outline_rounded,
                                color: context.uiDanger),
                          ),
                          onDismissed: (_) => viewModel.delete(session),
                          child: GestureDetector(
                            onTap: () => Navigator.pop(context, session),
                            onLongPress: () =>
                                _delete(context, viewModel, session),
                            child: AppCard(
                              padding: const EdgeInsets.all(16),
                              radius: 14,
                              shadow: false,
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      gradient: AppColors.purpleGradient,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(Icons.chat_rounded,
                                        color: AppColors.white, size: 18),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(session.title,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 14)),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${session.messages.length} ${l10n.chatMessagesCount} · ${DateTimeUtils.relativeTime(session.savedAt, locale: Localizations.localeOf(context).languageCode)}',
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: context.uiMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.chevron_right_rounded,
                                      color: context.uiMuted),
                                ],
                              ),
                            )
                                .animate(delay: Duration(milliseconds: 60 * i))
                                .fade()
                                .slideY(begin: 0.05, end: 0),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

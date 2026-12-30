import 'package:flutter/material.dart';

import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/confirm_dialog.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/chat.dart';
import '../../../models/travel_package_proposal.dart';
import '../view_models/chat_view_model.dart';
import 'chat_history_screen.dart';
import 'package_checkout_screen.dart';
import 'widgets/chat_bubble.dart';
import 'widgets/chat_failed_notice.dart';
import 'widgets/chat_input_bar.dart';
import 'widgets/chat_quick_prompts.dart';
import 'widgets/itinerary_card.dart';
import 'widgets/itinerary_plan_card.dart';
import 'widgets/package_card.dart';
import 'widgets/scoutly_bot_avatar.dart';

/// The talk with Scoutly AI.
class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key, this.create = ChatViewModel.new});

  final ChatViewModel Function() create;

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  late final _viewModel = widget.create();
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _viewModel.speak(
      language: Localizations.localeOf(context).languageCode,
      greeting: AppLocalizations.of(context).chatbotWelcome,
    );
  }

  @override
  void dispose() {
    _viewModel.dispose();
    _text.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text;
    if (text.trim().isEmpty || _viewModel.isAnswering) return;
    _text.clear();
    await _viewModel.send(text);
    _scrollToEnd();
  }

  Future<void> _ask(String question) async {
    await _viewModel.send(question);
    _scrollToEnd();
  }

  Future<void> _retry() async {
    await _viewModel.retry();
    _scrollToEnd();
  }

  Future<void> _startNew() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.clearChatTitle,
      message: l10n.clearChatMessage,
    );
    if (confirmed && mounted) _viewModel.startNew();
  }

  Future<void> _openHistory() async {
    final session = await Navigator.push<ChatSession>(
      context,
      MaterialPageRoute(builder: (_) => const ChatHistoryScreen()),
    );
    if (session == null || !mounted) return;
    _viewModel.open(session);
    _scrollToEnd();
  }

  void _checkOut(TravelPackageProposal package) => Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => PackageCheckoutScreen(proposal: package)),
      );

  Future<void> _saveItinerary(ChatMessage message) async {
    final l10n = AppLocalizations.of(context);
    try {
      await _viewModel.saveItinerary(message);
      if (mounted) AppSnackbar.success(context, l10n.chatItinerarySavedSuccess);
    } catch (_) {
      if (mounted) AppSnackbar.error(context, l10n.chatItinerarySaveFailed);
    }
  }

  void _scrollToEnd() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  /// Keeps the end of the answer in sight while it is written, unless the
  /// customer scrolled up to read.
  void _followAnswer() {
    final isAtEnd = !_scroll.hasClients || _scroll.position.extentAfter < 80;
    if (!_viewModel.isAnswering || !isAtEnd) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: _viewModel, builder: _page);

  Widget _page(BuildContext context, Widget? _) {
    _followAnswer();
    final l10n = AppLocalizations.of(context);
    final isAnswering = _viewModel.isAnswering;
    return Scaffold(
      appBar: AppBar(
        title: _Title(
          isAnswering: isAnswering,
          isDown: _viewModel.hasFailed,
        ),
        actions: [
          IconButton(
              icon: const Icon(Icons.history_rounded),
              onPressed: _openHistory,
              tooltip: l10n.chatHistoryTooltip),
          IconButton(
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: _startNew,
              tooltip: l10n.newChat),
        ],
      ),
      body: Column(
        children: [
          ChatQuickPrompts(onTap: _ask, isLoading: isAnswering),
          Expanded(child: _messages(l10n)),
          ChatInputBar(
            controller: _text,
            focusNode: _focus,
            isDark: Theme.of(context).brightness == Brightness.dark,
            isLoading: isAnswering,
            onSend: _send,
            onCancel: _viewModel.cancel,
          ),
        ],
      ),
    );
  }

  Widget _messages(AppLocalizations l10n) {
    final messages = _viewModel.messages;
    final end = _viewModel.hasFailed
        ? ChatFailedNotice(
            message: _viewModel.error ?? l10n.chatConnectionError,
            retryLabel: l10n.tryAgain,
            onRetry: _retry,
          )
        : _viewModel.isAnswering && !_viewModel.isWriting
            ? const ChatTyping()
            : null;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      itemCount: messages.length + (end == null ? 0 : 1),
      itemBuilder: (_, i) =>
          i == messages.length ? end : _message(l10n, messages[i]),
    );
  }

  Widget _message(AppLocalizations l10n, ChatMessage message) {
    final package = message.travelPackage;
    final plan = message.plan;
    final busy = _viewModel.isAnswering;
    if (package != null || plan != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message.text.trim().isNotEmpty) ChatBubble(message: message),
          if (plan != null) ItineraryPlanCard(plan: plan),
          if (package != null)
            PackageCard(
              proposal: package,
              onConfirm: busy ? null : () => _checkOut(package),
              onChange: busy ? null : () => _ask(l10n.packageChangeRequest),
              onRefresh: busy ? null : () => _ask(l10n.packageRefreshRequest),
            ),
        ],
      );
    }
    if (message.itineraryData case final itinerary? when message.isItinerary) {
      return ItineraryCard(
        data: itinerary,
        isSaved: message.isSavedItinerary,
        onSave: () => _saveItinerary(message),
      );
    }
    return ChatBubble(message: message);
  }
}

/// The name of Scoutly AI and whether it answers.
class _Title extends StatelessWidget {
  const _Title({required this.isAnswering, required this.isDown});

  final bool isAnswering;
  final bool isDown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = isDown ? context.uiDanger : context.uiSuccess;
    return Row(
      children: [
        ScoutlyBotAvatar(size: 34, interactive: true, isLoading: isAnswering),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.chatbotTitle,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
                Text(
                    isDown ? l10n.chatUnavailableStatus : l10n.chatOnlineStatus,
                    style: TextStyle(fontSize: 12, color: color)),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

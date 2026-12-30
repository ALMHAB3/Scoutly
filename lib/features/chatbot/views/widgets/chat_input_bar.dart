import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// Where the customer writes; the button sends or stops the answer.
class ChatInputBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool isDark;
  final bool isLoading;
  final VoidCallback onSend;
  final VoidCallback onCancel;

  const ChatInputBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isDark,
    required this.isLoading,
    required this.onSend,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : context.uiSurface,
        border: Border(
            top: BorderSide(
                color: isDark ? AppColors.darkBorder : context.uiBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color:
                      isDark ? AppColors.darkSurfaceSecondary : context.uiField,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                      color: isDark ? AppColors.darkBorder : context.uiBorder),
                ),
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  maxLines: 4,
                  minLines: 1,
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context).chatbotInputHint,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 13),
                    filled: false,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filled(
              tooltip: isLoading
                  ? AppLocalizations.of(context).cancel
                  : AppLocalizations.of(context).chatbotSend,
              onPressed: isLoading ? onCancel : onSend,
              style: IconButton.styleFrom(
                fixedSize: const Size(46, 46),
                padding: EdgeInsets.zero,
                backgroundColor:
                    isLoading ? AppColors.accentRed : AppColors.primary,
              ),
              icon: Icon(
                isLoading ? Icons.stop_rounded : Icons.send_rounded,
                color: AppColors.white,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

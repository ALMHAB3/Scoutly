import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/chat.dart';
import 'scoutly_bot_avatar.dart';

/// What the customer or Scoutly AI said.
class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isUser = message.isUser;

    final bubble = Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      constraints:
          BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
      decoration: BoxDecoration(
        gradient: isUser ? AppColors.primaryGradient : null,
        color:
            isUser ? null : (isDark ? AppColors.darkSurface : AppColors.white),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(isUser ? 18 : 4),
          bottomRight: Radius.circular(isUser ? 4 : 18),
        ),
        boxShadow: isUser
            ? []
            : [
                BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4)),
              ],
      ),
      child: Text(
        message.text,
        style: TextStyle(
          color: isUser
              ? AppColors.white
              : (isDark ? AppColors.darkTextPrimary : context.uiInk),
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );

    if (isUser) {
      return Align(alignment: AlignmentDirectional.centerEnd, child: bubble)
          .animate()
          .fade(duration: 200.ms)
          .slideX(begin: 0.05, end: 0);
    }

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsetsDirectional.only(end: 6, bottom: 2),
            child: const ScoutlyBotAvatar(size: 30, pose: BotPose.ready),
          ),
          Flexible(child: bubble),
        ],
      ),
    ).animate().fade(duration: 200.ms).slideX(begin: -0.05, end: 0);
  }
}

/// Scoutly AI thinks about its answer.
class ChatTyping extends StatelessWidget {
  const ChatTyping({super.key});

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsetsDirectional.only(end: 6),
            child: const ScoutlyBotAvatar(size: 30, pose: BotPose.think),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppColors.darkSurface
                  : AppColors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                  3,
                  (i) => Container(
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.6),
                            shape: BoxShape.circle),
                      )
                          .animate(onPlay: (c) => c.repeat())
                          .scale(
                            delay: Duration(milliseconds: 160 * i),
                            duration: const Duration(milliseconds: 480),
                            begin: const Offset(0.6, 0.6),
                            end: const Offset(1, 1),
                          )
                          .then()
                          .scale(
                              begin: const Offset(1, 1),
                              end: const Offset(0.6, 0.6))),
            ),
          ),
        ],
      ),
    );
  }
}

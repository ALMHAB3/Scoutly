import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/email_code_view_model.dart';
import 'auth_shared.dart';
import 'email_code_field.dart';

/// Where the code that was mailed is entered, and a new one is requested.
/// Whoever shows it rebuilds it when [viewModel] changes.
class EmailCodeForm extends StatelessWidget {
  const EmailCodeForm({
    super.key,
    required this.viewModel,
    required this.controller,
    required this.subtitle,
    required this.action,
    required this.onSubmit,
  });

  final EmailCodeViewModel viewModel;
  final TextEditingController controller;
  final String subtitle;

  /// The text of the button that sends the code.
  final String action;
  final VoidCallback onSubmit;

  Future<void> _resend(BuildContext context) async {
    if (!await viewModel.resend() || !context.mounted) return;
    controller.clear();
    AppSnackbar.success(
        context, AppLocalizations.of(context).resetCodeSentAgain);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        AuthTitle(
          line1: l10n.verifyTitleLine1,
          line2: l10n.verifyTitleLine2,
          subtitle: subtitle,
        ),
        const SizedBox(height: 12),
        _emailPill(context, l10n),
        const SizedBox(height: 20),
        EmailCodeField(
          controller: controller,
          label: l10n.verificationCodeHint,
          errorText: viewModel.isCodeIncomplete
              ? l10n.enterSixDigitCode
              : viewModel.error,
          enabled: !viewModel.isBusy,
          onChanged: (_) => viewModel.corrected(),
          onCompleted: onSubmit,
        ),
        const SizedBox(height: 20),
        AppButton.label(
          text: action,
          loading: viewModel.isBusy,
          onPressed: viewModel.isBusy ? null : onSubmit,
        ),
        const SizedBox(height: 8),
        if (viewModel.secondsToResend > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              l10n.resendInSeconds(viewModel.secondsToResend),
              style:
                  GoogleFonts.poppins(fontSize: 12, color: AppColors.authHint),
            ),
          )
        else
          AuthFooterLink(
            text: l10n.didntReceiveCode,
            link: l10n.resendCodeLink,
            onTap: () => _resend(context),
          ),
        Text(
          l10n.resetCodeSpamHint,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
              fontSize: 12, color: AppColors.authHint, height: 1.5),
        ),
      ],
    );
  }

  /// The address the code went to, with a way back to correct it.
  Widget _emailPill(BuildContext context, AppLocalizations l10n) => Material(
        color: AppColors.authNavy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => Navigator.of(context).maybePop(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      viewModel.email,
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.authText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    l10n.resetChangeEmail,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.authNavy,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

import '../../../l10n/app_localizations.dart';
import 'package:flutter/material.dart';

import '../../../routes/app_routes.dart';
import '../view_models/forgot_password_view_model.dart';
import 'widgets/auth_shared.dart';
import '../../../global_widgets/ui/ui.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen(
      {super.key, this.create = ForgotPasswordViewModel.new});

  final ForgotPasswordViewModel Function() create;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _viewModel = widget.create();
  final _emailCtrl = TextEditingController();

  @override
  void dispose() {
    _viewModel.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  void _send() {
    FocusScope.of(context).unfocus();
    _viewModel.send(
      _emailCtrl.text,
      enterCode: (email) async {
        if (!mounted) return;
        await Navigator.of(context)
            .pushNamed(AppRoutes.verifyCode, arguments: email);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      heroFraction: 0.34,
      signIcon: Icons.lock_reset_rounded,
      child: ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _buildForm(),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      children: [
        const ResetSteps(step: 1),
        AuthTitle(
          line1: AppLocalizations.of(context).forgotTitleLine1,
          line2: AppLocalizations.of(context).forgotTitleLine2,
          subtitle: AppLocalizations.of(context).forgotSubtitle,
        ),
        const SizedBox(height: 24),
        AuthInput(
          controller: _emailCtrl,
          hint: AppLocalizations.of(context).authEmailHint,
          icon: Icons.mail_outline_rounded,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          onSubmitted: (_) => _send(),
          errorText: _viewModel.isEmailInvalid
              ? AppLocalizations.of(context).authInvalidEmail
              : _viewModel.error,
          onChanged: (_) => _viewModel.corrected(),
        ),
        const SizedBox(height: 20),
        AppButton.label(
            text: AppLocalizations.of(context).sendResetCode,
            loading: _viewModel.isBusy,
            onPressed: _send),
        const SizedBox(height: 18),
        AuthFooterLink(
          text: AppLocalizations.of(context).rememberedIt,
          link: AppLocalizations.of(context).backToLoginLower,
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}

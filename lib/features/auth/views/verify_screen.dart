import '../../../l10n/app_localizations.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes

import '../../../core/utils/validators.dart';
import '../../../routes/app_routes.dart';
import '../view_models/verify_code_view_model.dart';
import 'widgets/email_code_form.dart';
import 'widgets/auth_shared.dart';
import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/ui/ui.dart';

class VerifyScreen extends StatefulWidget {
  const VerifyScreen({
    super.key,
    required this.email,
    this.create = VerifyCodeViewModel.new,
  });

  final String email;
  final VerifyCodeViewModel Function(String email) create;

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  late final _viewModel = widget.create(widget.email);
  final _codeCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  Timer? _redirectTimer;

  @override
  void dispose() {
    _redirectTimer?.cancel();
    _viewModel.dispose();
    _codeCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _verify() {
    FocusScope.of(context).unfocus();
    _viewModel.verify(_codeCtrl.text);
  }

  Future<void> _resetPassword() async {
    FocusScope.of(context).unfocus();
    final changed =
        await _viewModel.changePassword(_passwordCtrl.text, _confirmCtrl.text);
    if (!mounted) return;
    if (changed) {
      _redirectTimer = Timer(const Duration(seconds: 2), _goToLogin);
    } else if (_viewModel.step == ResetStep.code) {
      _codeCtrl.clear();
    }
  }

  void _goToLogin() {
    if (!mounted) return;
    _redirectTimer?.cancel();
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.auth,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(),
      );

  Widget _page() {
    return AuthScaffold(
      heroFraction: 0.30,
      signIcon: Icons.verified_user_rounded,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        switchInCurve: Curves.easeOut,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.06),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: switch (_viewModel.step) {
          ResetStep.code => _buildVerifyForm(),
          ResetStep.password => _buildResetForm(),
          ResetStep.done => _buildSuccess(),
        },
      ),
    );
  }

  Widget _buildVerifyForm() {
    final l10n = AppLocalizations.of(context);
    return Column(
      key: const ValueKey('verify'),
      children: [
        const ResetSteps(step: 2),
        EmailCodeForm(
          viewModel: _viewModel,
          controller: _codeCtrl,
          subtitle: l10n.resetCodeSubtitle,
          action: l10n.verifyCodeButton,
          onSubmit: _verify,
        ),
      ],
    );
  }

  Widget _buildResetForm() {
    final l10n = AppLocalizations.of(context);
    final password = _passwordCtrl.text;
    void changed(String _) => _viewModel.corrected();
    return Column(
      key: const ValueKey('reset'),
      children: [
        const ResetSteps(step: 3),
        AuthTitle(
          line1: l10n.newPasswordTitleLine1,
          line2: l10n.newPasswordTitleLine2,
          subtitle: l10n.newPasswordSubtitle,
        ),
        const SizedBox(height: 20),
        AuthInput(
          controller: _passwordCtrl,
          hint: l10n.newPasswordHint,
          icon: Icons.lock_outline_rounded,
          obscure: _obscurePassword,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          errorText: _viewModel.passwordProblem == PasswordProblem.tooShort
              ? l10n.passwordMinLength
              : _viewModel.error,
          onChanged: changed,
          suffix: _eye(
            _obscurePassword,
            () => setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
        PasswordStrengthBar(password: password),
        const SizedBox(height: 12),
        AuthInput(
          controller: _confirmCtrl,
          hint: l10n.confirmNewPasswordHint,
          icon: Icons.verified_user_outlined,
          obscure: _obscureConfirm,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          errorText: _viewModel.passwordProblem == PasswordProblem.different
              ? l10n.passwordsDontMatch
              : null,
          onChanged: changed,
          onSubmitted: (_) => _resetPassword(),
          suffix: _eye(
            _obscureConfirm,
            () => setState(() => _obscureConfirm = !_obscureConfirm),
          ),
        ),
        const SizedBox(height: 4),
        PasswordRule(
          text: l10n.passwordRuleLength,
          met: password.length >= Validators.minPasswordLength,
        ),
        PasswordRule(
          text: l10n.passwordRuleMatch,
          met: password.isNotEmpty && password == _confirmCtrl.text,
        ),
        const SizedBox(height: 20),
        AppButton.label(
          text: l10n.resetPasswordAction,
          loading: _viewModel.isBusy,
          onPressed: _viewModel.isBusy ? null : _resetPassword,
        ),
      ],
    );
  }

  Widget _buildSuccess() {
    return Column(
      key: const ValueKey('success'),
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.6, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Curves.elasticOut,
          builder: (_, value, child) =>
              Transform.scale(scale: value, child: child),
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.authNavy.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_outlined,
              size: 40,
              color: AppColors.authNavy,
            ),
          ),
        ),
        const SizedBox(height: 18),
        AuthTitle(
            line1: AppLocalizations.of(context).passwordResetTitleLine1,
            line2: AppLocalizations.of(context).passwordResetTitleLine2),
        const SizedBox(height: 10),
        Text(
          AppLocalizations.of(context).passwordUpdatedSuccess,
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 12.5,
            color: AppColors.authHint,
            height: 1.6,
          ),
        ),
        const SizedBox(height: 26),
        AppButton.label(
          text: AppLocalizations.of(context).backToLoginButton,
          onPressed: _goToLogin,
        ),
      ],
    );
  }

  Widget _eye(bool obscured, VoidCallback onTap) => IconButton(
        splashRadius: 20,
        tooltip: obscured
            ? AppLocalizations.of(context).showPassword
            : AppLocalizations.of(context).hidePassword,
        icon: Icon(
          obscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 20,
          color: AppColors.authHint,
        ),
        onPressed: onTap,
      );
}

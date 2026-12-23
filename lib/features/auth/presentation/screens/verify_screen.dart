import '../../../../l10n/app_localizations.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes

import '../../../../core/services/api_service.dart';
import '../../../../routes/app_routes.dart';
import '../../logic/auth_controller.dart';
import '../widgets/reset_code_field.dart';
import 'auth_shared.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../global_widgets/app_snackbar.dart';

class VerifyScreen extends StatefulWidget {
  final String email;
  final AuthController? authController;

  const VerifyScreen({super.key, required this.email, this.authController});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  late final AuthController _auth;
  final _codeCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  String? _error;
  String? _confirmError;
  bool _loading = false;
  bool _verified = false;
  bool _resetDone = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  Timer? _timer;
  Timer? _redirectTimer;
  int _cooldown = 0;

  /// The server ignores a new request within a minute of the last one.
  static const _resendSeconds = 60;

  bool get _isDemo => ApiService.instance.isDemoPasswordResetEnabled;

  @override
  void initState() {
    super.initState();
    _auth = widget.authController ?? AuthController();
    // A code was sent just before this screen opened.
    _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _redirectTimer?.cancel();
    if (widget.authController == null) _auth.dispose();
    _codeCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    final l10n = AppLocalizations.of(context);
    final code = _codeCtrl.text;
    if (code.length != ResetCodeField.length) {
      setState(() => _error = l10n.enterSixDigitCode);
      return;
    }

    setState(() {
      _error = null;
      _loading = true;
    });
    final success =
        await _auth.verifyResetCode(email: widget.email, code: code);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _verified = success;
      if (!success) _error = _failure;
    });
  }

  Future<void> _resetPassword() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    final l10n = AppLocalizations.of(context);
    setState(() {
      _error = _passwordCtrl.text.length < 8 ? l10n.passwordMinLength : null;
      _confirmError = _error == null && _passwordCtrl.text != _confirmCtrl.text
          ? l10n.passwordsDontMatch
          : null;
    });
    if (_error != null || _confirmError != null) return;

    setState(() => _loading = true);
    final success = await _auth.resetPassword(
      email: widget.email,
      code: _codeCtrl.text,
      newPassword: _passwordCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _resetDone = success;
      if (!success) {
        _error = _failure;
        // The code ran out while the password was being chosen, so the user
        // needs the step where a new one can be requested.
        if (_error == l10n.errorResetCodeInvalid) {
          _verified = false;
          _codeCtrl.clear();
        }
      }
    });
    if (success) {
      _redirectTimer = Timer(const Duration(seconds: 2), _goToLogin);
    }
  }

  String get _failure {
    final message = _auth.errorMessage;
    return message == null || message.isEmpty
        ? AppLocalizations.of(context).errorRequestFailed
        : message;
  }

  void _goToLogin() {
    if (!mounted) return;
    _redirectTimer?.cancel();
    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.auth,
      (route) => false,
    );
  }

  Future<void> _resendCode() async {
    if (_loading || _cooldown > 0) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final success = await _auth.sendResetCode(email: widget.email);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (success) {
        _codeCtrl.clear();
      } else {
        _error = _failure;
      }
    });
    if (success) {
      _startCooldown();
      AppSnackbar.success(
          context, AppLocalizations.of(context).resetCodeSentAgain);
    }
  }

  void _startCooldown() {
    _timer?.cancel();
    _cooldown = _resendSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_cooldown <= 1) {
        timer.cancel();
        if (mounted) setState(() => _cooldown = 0);
      } else if (mounted) {
        setState(() => _cooldown--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
        child: _resetDone
            ? _buildSuccess()
            : _verified
                ? _buildResetForm()
                : _buildVerifyForm(),
      ),
    );
  }

  Widget _buildVerifyForm() {
    final l10n = AppLocalizations.of(context);
    return Column(
      key: const ValueKey('verify'),
      children: [
        const ResetSteps(step: 2),
        AuthTitle(
          line1: l10n.verifyTitleLine1,
          line2: l10n.verifyTitleLine2,
          subtitle: l10n.resetCodeSubtitle,
        ),
        const SizedBox(height: 12),
        _emailPill(l10n),
        if (_isDemo) ...[
          const SizedBox(height: 12),
          _note(l10n.demoPasswordResetNotice),
        ],
        const SizedBox(height: 20),
        ResetCodeField(
          controller: _codeCtrl,
          label: l10n.verificationCodeHint,
          errorText: _error,
          enabled: !_loading,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onCompleted: _verify,
        ),
        const SizedBox(height: 20),
        AppButton.label(
          text: l10n.verifyCodeButton,
          loading: _loading,
          onPressed: _loading ? null : _verify,
        ),
        const SizedBox(height: 8),
        if (_cooldown > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              l10n.resendInSeconds(_cooldown),
              style:
                  GoogleFonts.poppins(fontSize: 12, color: AppColors.authHint),
            ),
          )
        else
          AuthFooterLink(
            text: l10n.didntReceiveCode,
            link: l10n.resendCodeLink,
            onTap: _resendCode,
          ),
        _note(l10n.resetCodeSpamHint),
      ],
    );
  }

  Widget _note(String text) => Text(
        text,
        textAlign: TextAlign.center,
        style: GoogleFonts.poppins(
            fontSize: 12, color: AppColors.authHint, height: 1.5),
      );

  /// The address the code went to, with a way back to correct it.
  Widget _emailPill(AppLocalizations l10n) => Material(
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
                      widget.email,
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

  Widget _buildResetForm() {
    final l10n = AppLocalizations.of(context);
    final password = _passwordCtrl.text;
    void changed(String _) => setState(() => _error = _confirmError = null);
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
          errorText: _error,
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
          errorText: _confirmError,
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
          met: password.length >= 8,
        ),
        PasswordRule(
          text: l10n.passwordRuleMatch,
          met: password.isNotEmpty && password == _confirmCtrl.text,
        ),
        const SizedBox(height: 20),
        AppButton.label(
          text: l10n.resetPasswordAction,
          loading: _loading,
          onPressed: _loading ? null : _resetPassword,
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
          _isDemo
              ? AppLocalizations.of(context).demoPasswordResetComplete
              : AppLocalizations.of(context).passwordUpdatedSuccess,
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

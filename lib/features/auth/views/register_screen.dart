import '../../../l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes

import '../../../models/country_phone_option.dart';
import '../../../routes/app_routes.dart';
import '../view_models/register_view_model.dart';
import 'confirm_email_screen.dart';
import 'widgets/auth_shared.dart';
import 'widgets/finish_sign_in.dart';
import 'widgets/photo_picker_avatar.dart';
import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/ui/ui.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, this.create = RegisterViewModel.new});

  final RegisterViewModel Function() create;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  late final _viewModel = widget.create();
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _obscurePass = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _viewModel.dispose();
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final result = await _viewModel.submit(
      name: _nameCtrl.text,
      username: _usernameCtrl.text,
      email: _emailCtrl.text,
      phone: _phoneCtrl.text,
      password: _passCtrl.text,
      confirmation: _confirmCtrl.text,
      enterCode: (details) async =>
          mounted &&
          await Navigator.of(context)
                  .pushNamed(AppRoutes.confirmEmail, arguments: details) ==
              ConfirmEmailScreen.usernameTaken,
    );
    // The page of the code enters the app itself.
    if (mounted && result != null && result.isFailure) {
      AppSnackbar.error(context, result.errorMessage!);
    }
  }

  Future<void> _socialLogin(SocialAccount account) async {
    final result = await _viewModel.signInWith(account);
    if (mounted) finishSignIn(context, result);
  }

  /// What is wrong with [field], or null.
  String? _error(RegisterField field) {
    if (!_viewModel.problems.contains(field)) return null;
    final l10n = AppLocalizations.of(context);
    final country = _viewModel.country;
    return switch (field) {
      RegisterField.name => l10n.fullNameHint,
      RegisterField.username =>
        _viewModel.isUsernameTaken ? l10n.usernameTaken : l10n.usernameRules,
      RegisterField.email => l10n.authInvalidEmail,
      RegisterField.phone =>
        country.minNationalDigits == country.maxNationalDigits
            ? l10n.phoneExactDigits(country.maxNationalDigits, country.name)
            : l10n.phoneDigitRange(country.minNationalDigits,
                country.maxNationalDigits, country.name),
      RegisterField.password => l10n.passwordMinLength,
      RegisterField.confirmation => l10n.passwordsDontMatch,
      RegisterField.terms => l10n.acceptTermsError,
    };
  }

  Future<void> _selectPhoneCountry() async {
    final country = await showModalBottomSheet<CountryPhoneOption>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.65,
          child: ListView.builder(
            itemCount: CountryPhoneOption.supported.length,
            itemBuilder: (context, index) {
              final option = CountryPhoneOption.supported[index];
              return ListTile(
                leading:
                    Text(option.flag, style: const TextStyle(fontSize: 24)),
                title: Text(option.name),
                trailing: Text('+${option.dialCode}',
                    textDirection: TextDirection.ltr),
                onTap: () => Navigator.pop(context, option),
              );
            },
          ),
        ),
      ),
    );
    if (country == null || !mounted) return;

    final digitCount = _phoneCtrl.text.length > country.maxNationalDigits
        ? country.maxNationalDigits
        : _phoneCtrl.text.length;
    final digits = _phoneCtrl.text.substring(0, digitCount);
    _phoneCtrl.value = TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: digits.length),
    );
    _viewModel.country = country;
  }

  Widget _countryCode() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: _selectPhoneCountry,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                Text(_viewModel.country.flag,
                    style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 4),
                Text(
                  '+${_viewModel.country.dialCode}',
                  textDirection: TextDirection.ltr,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: AppColors.authText,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Icon(Icons.arrow_drop_down,
                    size: 18, color: AppColors.authHint),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(width: 1, height: 26, color: AppColors.authLine),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _phoneNumberInput() {
    // A phone number is read from left to right in Arabic too, so the code
    // stays left of it: at the end of an Arabic field.
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    const icon = Padding(
      padding: EdgeInsetsDirectional.only(start: 14, end: 8),
      child: Icon(Icons.phone_outlined, size: 20, color: AppColors.authHint),
    );
    return TextField(
      controller: _phoneCtrl,
      keyboardType: TextInputType.phone,
      textDirection: TextDirection.ltr,
      textInputAction: TextInputAction.next,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(_viewModel.country.maxNationalDigits),
      ],
      onChanged: (_) => _viewModel.corrected(RegisterField.phone),
      style: GoogleFonts.poppins(fontSize: 14, color: AppColors.authText),
      cursorColor: AppColors.authNavy,
      decoration: InputDecoration(
        hintText: AppLocalizations.of(context).phoneHint,
        hintStyle: GoogleFonts.poppins(fontSize: 13, color: AppColors.authHint),
        errorText: _error(RegisterField.phone),
        errorStyle:
            GoogleFonts.poppins(fontSize: 12, color: AppColors.authError),
        prefixIcon: isRtl
            ? icon
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [icon, _countryCode()],
              ),
        suffixIcon: isRtl
            ? Padding(
                padding: const EdgeInsets.only(left: 14),
                child: _countryCode(),
              )
            : null,
        prefixIconConstraints: const BoxConstraints(minHeight: 52),
        suffixIconConstraints: const BoxConstraints(minHeight: 52),
        filled: true,
        fillColor: AppColors.authFieldBackground,
        contentPadding: const EdgeInsets.symmetric(vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.authNavy, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.authError, width: 1.2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.authError, width: 1.4),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final termsError = _error(RegisterField.terms);
    return AuthScaffold(
      heroFraction: 0.30,
      signIcon: Icons.confirmation_number_rounded,
      child: Column(
        children: [
          PhotoPickerAvatar(
            initialFile: _viewModel.photo,
            size: 72,
            onChanged: (photo) => _viewModel.photo = photo,
          ),
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context).addProfilePhotoOptional,
            style: GoogleFonts.poppins(fontSize: 12, color: AppColors.authHint),
          ),
          const SizedBox(height: 12),
          AuthTitle(
            line1: AppLocalizations.of(context).registerTitleLine1,
            line2: AppLocalizations.of(context).registerTitleLine2,
          ),
          const SizedBox(height: 20),
          AuthInput(
            controller: _nameCtrl,
            hint: AppLocalizations.of(context).fullNameHint,
            icon: Icons.person_outline_rounded,
            textInputAction: TextInputAction.next,
            errorText: _error(RegisterField.name),
            onChanged: (_) => _viewModel.corrected(RegisterField.name),
          ),
          const SizedBox(height: 12),
          AuthInput(
            controller: _usernameCtrl,
            hint: AppLocalizations.of(context).usernameOptionalHint,
            icon: Icons.alternate_email_rounded,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.next,
            errorText: _error(RegisterField.username),
            onChanged: (_) => _viewModel.corrected(RegisterField.username),
          ),
          const SizedBox(height: 12),
          AuthInput(
            controller: _emailCtrl,
            hint: AppLocalizations.of(context).authEmailHint,
            icon: Icons.mail_outline_rounded,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            errorText: _error(RegisterField.email),
            onChanged: (_) => _viewModel.corrected(RegisterField.email),
          ),
          const SizedBox(height: 12),
          _phoneNumberInput(),
          const SizedBox(height: 12),
          AuthInput(
            controller: _passCtrl,
            hint: AppLocalizations.of(context).createPasswordHint,
            icon: Icons.lock_outline_rounded,
            obscure: _obscurePass,
            textInputAction: TextInputAction.next,
            errorText: _error(RegisterField.password),
            onChanged: (_) => _viewModel.corrected(RegisterField.password),
            suffix: _eye(_obscurePass,
                () => setState(() => _obscurePass = !_obscurePass)),
          ),
          PasswordStrengthBar(password: _passCtrl.text),
          const SizedBox(height: 12),
          AuthInput(
            controller: _confirmCtrl,
            hint: AppLocalizations.of(context).confirmPasswordHint,
            icon: Icons.verified_user_outlined,
            obscure: _obscureConfirm,
            textInputAction: TextInputAction.done,
            errorText: _error(RegisterField.confirmation),
            onChanged: (_) => _viewModel.corrected(RegisterField.confirmation),
            suffix: _eye(_obscureConfirm,
                () => setState(() => _obscureConfirm = !_obscureConfirm)),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: Checkbox(
                  value: _viewModel.agreed,
                  activeColor: AppColors.authNavy,
                  side: BorderSide(
                    color: termsError != null
                        ? AppColors.authError
                        : AppColors.authCheckboxBorder,
                    width: 1.4,
                  ),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5)),
                  onChanged: (v) => _viewModel.agreed = v ?? false,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text.rich(
                    TextSpan(
                      text: AppLocalizations.of(context).agreeToThe,
                      style: GoogleFonts.poppins(
                          fontSize: 12, color: AppColors.authHint),
                      children: [
                        TextSpan(
                          text: AppLocalizations.of(context).termsOfService,
                          style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.authNavy),
                        ),
                        TextSpan(
                          text: Localizations.localeOf(context).languageCode ==
                                  'ar'
                              ? ' و'
                              : ' and ',
                        ),
                        TextSpan(
                          text: AppLocalizations.of(context).privacyPolicy,
                          style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.authNavy),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (termsError != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(top: 4, start: 30),
                child: Text(termsError,
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.authError)),
              ),
            ),
          const SizedBox(height: 18),
          AppButton.label(
              text: AppLocalizations.of(context).createAccountButton,
              loading: _viewModel.isBusy,
              onPressed: _submit),
          if (_viewModel.offersSocialSignIn) ...[
            const SizedBox(height: 16),
            const OrDivider(),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AppButton.icon(
                    label: Text('Google'),
                    icon: const GoogleG(),
                    onPressed: () => _socialLogin(SocialAccount.google),
                    variant: AppButtonVariant.secondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton.icon(
                    label: Text('Apple'),
                    icon: const Icon(Icons.apple,
                        size: 22, color: AppColors.black),
                    onPressed: () => _socialLogin(SocialAccount.apple),
                    variant: AppButtonVariant.secondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          AuthFooterLink(
            text: AppLocalizations.of(context).alreadyHaveAccount,
            link: AppLocalizations.of(context).loginButton,
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }

  Widget _eye(bool obscured, VoidCallback onTap) => IconButton(
        tooltip: obscured
            ? AppLocalizations.of(context).hidePassword
            : AppLocalizations.of(context).showPassword,
        splashRadius: 20,
        icon: Icon(
          obscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 20,
          color: AppColors.authHint,
        ),
        onPressed: onTap,
      );
}

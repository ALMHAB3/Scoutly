import 'package:flutter/material.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/views/widgets/auth_text_field.dart';
import '../view_models/change_password_view_model.dart';
import '../../../global_widgets/ui/ui.dart';

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen(
      {super.key, this.create = ChangePasswordViewModel.new});

  final ChangePasswordViewModel Function() create;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  late final _viewModel = widget.create();
  bool _showCurrent = false, _showNew = false, _showConfirm = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    // Shows what is wrong beside each field; the view model decides.
    _formKey.currentState!.validate();
    final result = await _viewModel.change(
      current: _currentCtrl.text,
      replacement: _newCtrl.text,
      confirmation: _confirmCtrl.text,
    );
    if (result == null || !mounted) return;
    if (result.isSuccess) {
      AppSnackbar.success(
          context, AppLocalizations.of(context).passwordChangedSuccess);
      Navigator.pop(context);
    } else {
      AppSnackbar.error(context, result.errorMessage!);
    }
  }

  FormFieldValidator<String> _validator(PasswordField field, String label) =>
      (value) =>
          switch (field.problem(value ?? '', replacement: _newCtrl.text)) {
            PasswordProblem.missing => label,
            PasswordProblem.tooShort ||
            PasswordProblem.different =>
              AppLocalizations.of(context).genericError,
            null => null,
          };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.changePasswordTitle)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              AuthTextField(
                  controller: _currentCtrl,
                  label: l10n.currentPasswordLabel,
                  icon: Icons.lock_outlined,
                  obscureText: !_showCurrent,
                  validator: _validator(
                      PasswordField.current, l10n.currentPasswordLabel),
                  suffixIcon: IconButton(
                      tooltip:
                          _showCurrent ? l10n.hidePassword : l10n.showPassword,
                      icon: Icon(_showCurrent
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () =>
                          setState(() => _showCurrent = !_showCurrent))),
              const SizedBox(height: 14),
              AuthTextField(
                  controller: _newCtrl,
                  label: l10n.newPasswordLabel,
                  icon: Icons.lock_outlined,
                  obscureText: !_showNew,
                  validator: _validator(
                      PasswordField.replacement, l10n.newPasswordLabel),
                  suffixIcon: IconButton(
                      tooltip: _showNew ? l10n.hidePassword : l10n.showPassword,
                      icon: Icon(_showNew
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () => setState(() => _showNew = !_showNew))),
              const SizedBox(height: 14),
              AuthTextField(
                  controller: _confirmCtrl,
                  label: l10n.confirmPasswordLabel,
                  icon: Icons.lock_outlined,
                  obscureText: !_showConfirm,
                  textInputAction: TextInputAction.done,
                  validator: _validator(
                      PasswordField.confirmation, l10n.confirmPasswordLabel),
                  onFieldSubmitted: (_) => _change(),
                  suffixIcon: IconButton(
                      tooltip:
                          _showConfirm ? l10n.hidePassword : l10n.showPassword,
                      icon: Icon(_showConfirm
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined),
                      onPressed: () =>
                          setState(() => _showConfirm = !_showConfirm))),
              const SizedBox(height: 28),
              ListenableBuilder(
                  listenable: _viewModel,
                  builder: (_, __) => AppButton.label(
                      text: l10n.saveChanges,
                      loading: _viewModel.isSaving,
                      onPressed: _change)),
            ],
          ),
        ),
      ),
    );
  }
}

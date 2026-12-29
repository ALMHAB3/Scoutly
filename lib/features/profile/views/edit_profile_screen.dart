import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../global_widgets/app_snackbar.dart';
import '../../../global_widgets/phone_field.dart';
import '../../../l10n/app_localizations.dart';
import '../../auth/views/widgets/auth_text_field.dart';
import '../../auth/views/widgets/photo_picker_avatar.dart';
import '../view_models/edit_profile_view_model.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../core/security/no_screenshot_mixin.dart';
import 'widgets/passport_details_section.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.create = EditProfileViewModel.new});

  final EditProfileViewModel Function() create;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen>
    with NoScreenshotMixin<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _viewModel = widget.create();
  late final _nameCtrl = TextEditingController(text: _viewModel.user?.name);
  late final _usernameCtrl =
      TextEditingController(text: _viewModel.user?.username);
  late final _phoneCtrl = TextEditingController(text: _viewModel.user?.phone);

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _phoneCtrl.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    // Shows what is wrong beside each field; the view model decides.
    _formKey.currentState!.validate();
    final result = await _viewModel.save(
      name: _nameCtrl.text,
      username: _usernameCtrl.text,
      phone: _phoneCtrl.text,
    );
    if (result == null || !mounted) return;
    if (result.isSuccess) {
      AppSnackbar.success(
          context, AppLocalizations.of(context).profileUpdatedSuccess);
      Navigator.pop(context);
    } else {
      AppSnackbar.error(context, result.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.personalData)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Center(
                  child: PhotoPickerAvatar(
                      onChanged: (photo) => _viewModel.photo = photo)),
              const SizedBox(height: 28),
              AuthTextField(
                  controller: _nameCtrl,
                  label: l10n.nameLabel,
                  icon: Icons.person_outline,
                  validator: (value) =>
                      _viewModel.problem(ProfileField.name, value ?? '') == null
                          ? null
                          : l10n.nameLabel),
              const SizedBox(height: 14),
              TextFormField(
                controller: _usernameCtrl,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.visiblePassword,
                textInputAction: TextInputAction.next,
                validator: (value) =>
                    _viewModel.problem(ProfileField.username, value ?? '') ==
                            null
                        ? null
                        : l10n.usernameRules,
                decoration: InputDecoration(
                  labelText: l10n.usernameLabel,
                  helperText: l10n.usernameRules,
                  helperMaxLines: 2,
                  errorMaxLines: 2,
                  prefixIcon: const Icon(Icons.alternate_email_rounded,
                      color: AppColors.textSecondary, size: 20),
                ),
              ),
              const SizedBox(height: 14),
              PhoneField(
                  controller: _phoneCtrl,
                  label: l10n.phoneLabel,
                  validator: (value) => switch (
                          _viewModel.problem(ProfileField.phone, value ?? '')) {
                        ProfileFieldProblem.missing => l10n.phoneLabel,
                        ProfileFieldProblem.invalid => l10n.genericError,
                        null => null,
                      }),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: _viewModel.user?.email ?? '',
                readOnly: true,
                textDirection: TextDirection.ltr,
                style: TextStyle(color: context.uiMuted),
                decoration: InputDecoration(
                  labelText: l10n.emailLabel,
                  prefixIcon: const Icon(Icons.lock_outline_rounded,
                      color: AppColors.textSecondary, size: 20),
                ),
              ),
              const SizedBox(height: 24),
              const PassportDetailsSection(),
              const SizedBox(height: 28),
              ListenableBuilder(
                listenable: _viewModel,
                builder: (_, __) => AppButton.label(
                    text: l10n.saveChanges,
                    loading: _viewModel.isSaving,
                    onPressed: _save),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

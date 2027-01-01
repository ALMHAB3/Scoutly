import 'package:flutter/material.dart';

import '../../../../core/constants/passport_countries.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/confirm_dialog.dart';
import '../../../../global_widgets/nationality_field.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/passport_profile.dart';
import '../../view_models/passport_details_view_model.dart';

class PassportDetailsSection extends StatefulWidget {
  const PassportDetailsSection(
      {super.key, this.create = PassportDetailsViewModel.new});

  final PassportDetailsViewModel Function() create;

  @override
  State<PassportDetailsSection> createState() => _PassportDetailsSectionState();
}

class _PassportDetailsSectionState extends State<PassportDetailsSection> {
  late final _viewModel = widget.create();
  final _fullName = TextEditingController();
  final _dateOfBirth = TextEditingController();
  final _nationality = TextEditingController();
  final _passportNumber = TextEditingController();
  final _issuingCountry = TextEditingController();
  final _passportExpiry = TextEditingController();

  bool _showNumber = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fullName.dispose();
    _dateOfBirth.dispose();
    _nationality.dispose();
    _passportNumber.dispose();
    _issuingCountry.dispose();
    _passportExpiry.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final stored = await _viewModel.load();
    if (stored != null && mounted) _fill(stored);
  }

  void _fill(PassportProfile passport) {
    _fullName.text = passport.fullName;
    _dateOfBirth.text = passport.dateOfBirth;
    _nationality.text = passport.nationality;
    _passportNumber.text = passport.passportNumber;
    _issuingCountry.text = passport.issuingCountry;
    _passportExpiry.text = passport.passportExpiry;
  }

  Future<void> _chooseImage() async {
    final problem = await _viewModel.choosePhoto();
    if (problem == null || !mounted) return;
    final l10n = AppLocalizations.of(context);
    AppSnackbar.error(
      context,
      switch (problem) {
        PhotoProblem.tooLarge => l10n.errorPhotoTooLarge,
        PhotoProblem.failed => l10n.genericError,
      },
    );
  }

  Future<void> _pickDate(
    TextEditingController controller, {
    required bool birthDate,
  }) async {
    final now = _viewModel.today;
    final current = DateTime.tryParse(controller.text);
    final firstDate = DateTime(1900);
    final lastDate = birthDate ? now : DateTime(now.year + 20, 12, 31);
    final defaultDate =
        birthDate ? DateTime(now.year - 30, 1, 1) : DateTime(now.year + 5);
    final initial = current == null
        ? defaultDate
        : current.isBefore(firstDate)
            ? firstDate
            : current.isAfter(lastDate)
                ? lastDate
                : current;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked == null || !mounted) return;
    controller.text = _formatDate(picked);
    _viewModel.edited();
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  Future<void> _save() async {
    final outcome = await _viewModel.save(
      fullName: _fullName.text,
      dateOfBirth: _dateOfBirth.text,
      nationality: _nationality.text,
      number: _passportNumber.text,
      issuingCountry: _issuingCountry.text,
      expiry: _passportExpiry.text,
    );
    if (outcome == null || !mounted) return;
    final l10n = AppLocalizations.of(context);
    switch (outcome) {
      case PassportSave.invalid:
        AppSnackbar.error(context, l10n.passportProfileInvalid);
      case PassportSave.failed:
        AppSnackbar.error(context, l10n.passportSaveFailed);
      case PassportSave.saved:
        AppSnackbar.success(context, l10n.passportDetailsSaved);
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.deletePassportDetailsTitle,
      message: l10n.deletePassportDetailsMessage,
    );
    if (!confirmed || !mounted) return;
    final deleted = await _viewModel.delete();
    if (!mounted) return;
    if (!deleted) {
      AppSnackbar.error(context, l10n.passportSaveFailed);
      return;
    }
    _fill(const PassportProfile.empty());
    AppSnackbar.success(context, l10n.passportDetailsDeleted);
  }

  Widget _textField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextCapitalization capitalization = TextCapitalization.words,
    TextInputType? keyboardType,
    int maxLength = 120,
    bool ltr = false,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      textDirection: ltr ? TextDirection.ltr : null,
      textCapitalization: capitalization,
      keyboardType: keyboardType,
      autocorrect: false,
      enableSuggestions: false,
      obscureText: obscureText,
      maxLength: maxLength,
      onChanged: (_) => _viewModel.edited(),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: suffixIcon,
        counterText: '',
      ),
    );
  }

  Widget _dateField({
    required TextEditingController controller,
    required String label,
    required bool birthDate,
  }) {
    return TextField(
      controller: controller,
      readOnly: true,
      textDirection: TextDirection.ltr,
      onTap: () => _pickDate(controller, birthDate: birthDate),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.calendar_today_outlined),
        suffixIcon: const Icon(Icons.expand_more_rounded),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _form(context),
      );

  Widget _form(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final form = _viewModel;
    final imageBytes = form.photo;

    return AppCard(
      padding: const EdgeInsets.all(16),
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.passportDetails,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (form.isLoading) ...[
            const SizedBox(height: 20),
            const LinearProgressIndicator(),
          ],
          if (form.loadFailed) ...[
            const SizedBox(height: 12),
            Text(l10n.passportLoadFailed,
                style: TextStyle(color: context.uiDanger)),
          ],
          const SizedBox(height: 16),
          _textField(
            controller: _fullName,
            label: l10n.passportFullName,
            icon: Icons.person_outline_rounded,
          ),
          const SizedBox(height: 10),
          _dateField(
            controller: _dateOfBirth,
            label: l10n.passportDateOfBirth,
            birthDate: true,
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: ValueKey(form.gender),
            initialValue: form.gender.isEmpty ? null : form.gender,
            decoration: InputDecoration(
              labelText: l10n.passportGender,
              prefixIcon: const Icon(Icons.person_pin_outlined),
            ),
            items: [
              DropdownMenuItem(value: 'M', child: Text(l10n.passportSexMale)),
              DropdownMenuItem(value: 'F', child: Text(l10n.passportSexFemale)),
            ],
            onChanged: (value) {
              if (value != null) form.gender = value;
            },
          ),
          const SizedBox(height: 10),
          NationalityField(
            controller: _nationality,
            decoration: InputDecoration(
              labelText: l10n.passportNationality,
              prefixIcon: const Icon(Icons.public_rounded),
            ),
            onChanged: (nationality) {
              // The code of the country comes with it.
              _issuingCountry.text =
                  countryOfNationality(nationality)?.iso ?? '';
              _viewModel.edited();
            },
          ),
          const SizedBox(height: 10),
          _textField(
            controller: _passportNumber,
            label: l10n.visaPassportNumber,
            icon: Icons.badge_outlined,
            capitalization: TextCapitalization.characters,
            keyboardType: TextInputType.visiblePassword,
            maxLength: 20,
            ltr: true,
            obscureText: !_showNumber,
            suffixIcon: IconButton(
              tooltip: _showNumber
                  ? l10n.hidePassportNumber
                  : l10n.showPassportNumber,
              onPressed: () => setState(() => _showNumber = !_showNumber),
              icon: Icon(
                _showNumber
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
            ),
          ),
          const SizedBox(height: 10),
          _textField(
            controller: _issuingCountry,
            label: l10n.passportIssuingCountry,
            icon: Icons.flag_outlined,
            capitalization: TextCapitalization.characters,
            maxLength: 2,
            ltr: true,
          ),
          const SizedBox(height: 10),
          _dateField(
            controller: _passportExpiry,
            label: l10n.passportExpiry,
            birthDate: false,
          ),
          const SizedBox(height: 14),
          Text(
            l10n.passportPhotoLabel,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                width: 76,
                height: 76,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: context.uiSurface,
                  border: Border.all(color: context.uiBorder),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: imageBytes != null
                    ? Image.memory(imageBytes, fit: BoxFit.cover)
                    : Icon(
                        form.hasStoredPhoto
                            ? Icons.lock_outline_rounded
                            : Icons.credit_card_outlined,
                        color: context.uiMuted,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                      onPressed: form.isSaving ? null : _chooseImage,
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(l10n.uploadPassportPhoto),
                    ),
                    Text(
                      form.hasStoredPhoto || form.hasNewPhoto
                          ? l10n.passportPhotoStored
                          : l10n.passportProfilePhotoHint,
                      style: TextStyle(color: context.uiMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppButton.label(
            text: l10n.savePassportDetails,
            loading: form.isSaving,
            onPressed: form.isSaving || form.isLoading ? null : _save,
          ),
          if (form.isStored) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.center,
              child: TextButton.icon(
                onPressed: form.isSaving ? null : _delete,
                icon: Icon(Icons.delete_outline, color: context.uiDanger),
                label: Text(l10n.deletePassportDetails),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

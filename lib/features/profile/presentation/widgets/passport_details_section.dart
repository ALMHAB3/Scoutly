import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/confirm_dialog.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../logic/profile_controller.dart';

class PassportDetailsSection extends StatefulWidget {
  const PassportDetailsSection({super.key});

  @override
  State<PassportDetailsSection> createState() => _PassportDetailsSectionState();
}

class _PassportDetailsSectionState extends State<PassportDetailsSection> {
  final _controller = ProfileController();
  final _fullName = TextEditingController();
  final _dateOfBirth = TextEditingController();
  final _nationality = TextEditingController();
  final _passportNumber = TextEditingController();
  final _issuingCountry = TextEditingController();
  final _passportExpiry = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _showNumber = false;
  bool _hasStoredData = false;
  bool _hasStoredImage = false;
  bool _formEdited = false;
  String _gender = '';
  Uint8List? _storedImageBytes;
  XFile? _selectedImage;
  Uint8List? _selectedImageBytes;
  String? _loadError;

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
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _controller.loadPassportProfile();
    if (!mounted) return;
    if (result.isFailure || result.data == null) {
      setState(() {
        _loading = false;
        _loadError = AppLocalizations.of(context).passportLoadFailed;
      });
      return;
    }

    final profile = result.data!;
    setState(() {
      if (!_formEdited) {
        _fullName.text = profile.fullName;
        _dateOfBirth.text = profile.dateOfBirth;
        _gender = profile.gender;
        _nationality.text = profile.nationality;
        _passportNumber.text = profile.passportNumber;
        _issuingCountry.text = profile.issuingCountry;
        _passportExpiry.text = profile.passportExpiry;
      }
      _hasStoredData = profile.passportNumber.isNotEmpty;
      _hasStoredImage = profile.hasImage;
      _loading = false;
      _loadError = null;
    });
    if (profile.hasImage) {
      final photo = await _controller.loadPassportImage();
      if (!mounted) return;
      if (photo.isSuccess) {
        setState(() => _storedImageBytes = photo.data);
      }
    }
  }

  Future<void> _chooseImage() async {
    final l10n = AppLocalizations.of(context);
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 88,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        if (mounted) AppSnackbar.error(context, l10n.errorPhotoTooLarge);
        return;
      }
      if (!mounted) return;
      setState(() {
        _selectedImage = image;
        _selectedImageBytes = bytes;
      });
    } catch (_) {
      if (mounted) AppSnackbar.error(context, l10n.genericError);
    }
  }

  Future<void> _pickDate(
    TextEditingController controller, {
    required bool birthDate,
  }) async {
    final now = DateUtils.dateOnly(DateTime.now());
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
    setState(() {
      controller.text = _formatDate(picked);
      _formEdited = true;
    });
  }

  String _formatDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  bool _isValid() {
    final now = DateUtils.dateOnly(DateTime.now());
    final dob = DateTime.tryParse(_dateOfBirth.text.trim());
    final expiry = DateTime.tryParse(_passportExpiry.text.trim());
    return RegExp(r"^[\p{L}][\p{L} .'-]{0,119}$", unicode: true)
            .hasMatch(_fullName.text.trim()) &&
        dob != null &&
        !DateUtils.dateOnly(dob).isAfter(now) &&
        const {'M', 'F', 'X'}.contains(_gender) &&
        RegExp(r"^[\p{L}][\p{L} .'-]{1,59}$", unicode: true)
            .hasMatch(_nationality.text.trim()) &&
        RegExp(r'^[A-Za-z0-9]{5,20}$').hasMatch(_passportNumber.text.trim()) &&
        RegExp(r'^[A-Za-z]{2}$').hasMatch(_issuingCountry.text.trim()) &&
        expiry != null &&
        DateUtils.dateOnly(expiry).isAfter(now);
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    if (!_isValid()) {
      AppSnackbar.error(context, l10n.passportProfileInvalid);
      return;
    }
    setState(() => _saving = true);
    final result = await _controller.savePassportProfile(
      fullName: _fullName.text.trim(),
      dateOfBirth: _dateOfBirth.text.trim(),
      gender: _gender,
      nationality: _nationality.text.trim(),
      passportNumber: _passportNumber.text.trim().toUpperCase(),
      issuingCountry: _issuingCountry.text.trim().toUpperCase(),
      passportExpiry: _passportExpiry.text.trim(),
      passportPhoto: _selectedImage,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.isFailure) {
      AppSnackbar.error(context, l10n.passportSaveFailed);
      return;
    }
    setState(() {
      _hasStoredData = true;
      _hasStoredImage = result.data?.hasImage ?? _hasStoredImage;
      _storedImageBytes = _selectedImageBytes ?? _storedImageBytes;
      _selectedImage = null;
      _selectedImageBytes = null;
      _loadError = null;
      _formEdited = false;
    });
    AppSnackbar.success(context, l10n.passportDetailsSaved);
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.deletePassportDetailsTitle,
      message: l10n.deletePassportDetailsMessage,
    );
    if (!confirmed || !mounted) return;

    setState(() => _saving = true);
    final result = await _controller.deletePassportProfile();
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.isFailure) {
      AppSnackbar.error(context, l10n.passportSaveFailed);
      return;
    }
    setState(() {
      for (final controller in [
        _fullName,
        _dateOfBirth,
        _nationality,
        _passportNumber,
        _issuingCountry,
        _passportExpiry,
      ]) {
        controller.clear();
      }
      _gender = '';
      _hasStoredData = false;
      _formEdited = false;
      _hasStoredImage = false;
      _storedImageBytes = null;
      _selectedImage = null;
      _selectedImageBytes = null;
      _loadError = null;
    });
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
      onChanged: (_) => _formEdited = true,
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final imageBytes = _selectedImageBytes ?? _storedImageBytes;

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
          const SizedBox(height: 8),
          Text(
            l10n.passportEncryptedNotice,
            style: TextStyle(color: context.uiMuted, height: 1.45),
          ),
          if (_loading) ...[
            const SizedBox(height: 20),
            const LinearProgressIndicator(),
          ],
          if (_loadError != null) ...[
            const SizedBox(height: 12),
            Text(_loadError!, style: TextStyle(color: context.uiDanger)),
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
            key: ValueKey(_gender),
            initialValue: _gender.isEmpty ? null : _gender,
            decoration: InputDecoration(
              labelText: l10n.passportGender,
              prefixIcon: const Icon(Icons.person_pin_outlined),
            ),
            items: [
              DropdownMenuItem(value: 'M', child: Text(l10n.passportSexMale)),
              DropdownMenuItem(value: 'F', child: Text(l10n.passportSexFemale)),
              DropdownMenuItem(
                  value: 'X', child: Text(l10n.passportSexUnspecified)),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _gender = value;
                _formEdited = true;
              });
            },
          ),
          const SizedBox(height: 10),
          _textField(
            controller: _nationality,
            label: l10n.passportNationality,
            icon: Icons.public_rounded,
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
                        _hasStoredImage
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
                      onPressed: _saving ? null : _chooseImage,
                      icon: const Icon(Icons.upload_file_outlined),
                      label: Text(l10n.uploadPassportPhoto),
                    ),
                    Text(
                      _hasStoredImage || _selectedImage != null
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
            loading: _saving,
            onPressed: _saving || _loading ? null : _save,
          ),
          if (_hasStoredData) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.center,
              child: TextButton.icon(
                onPressed: _saving ? null : _delete,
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

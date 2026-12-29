import 'package:flutter/material.dart';

import '../../../../core/services/api_result.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/transfer_driver_view_model.dart';

/// Lets a taxi partner set the driver and car of one ride. The customer sees
/// these details on the ride screen; an empty name removes the driver.
class TransferDriverSheet extends StatefulWidget {
  const TransferDriverSheet({super.key, required this.create});

  final TransferDriverViewModel Function() create;

  static Future<bool?> show(BuildContext context, int transferId) =>
      showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (_) => TransferDriverSheet(
            create: () => TransferDriverViewModel(transferId)),
      );

  @override
  State<TransferDriverSheet> createState() => _TransferDriverSheetState();
}

class _TransferDriverSheetState extends State<TransferDriverSheet> {
  final _form = GlobalKey<FormState>();
  late final _driver = widget.create();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _driver.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await _driver.load();
    if (result.isFailure && mounted) _showError(result);
  }

  Future<void> _save() {
    // Shows what is wrong beside each field; the view model decides.
    _form.currentState!.validate();
    return _close(_driver.save());
  }

  Future<void> _close(Future<ApiResult<void>?> saving) async {
    final result = await saving;
    if (result == null || !mounted) return;
    if (result.isFailure) return _showError(result);
    AppSnackbar.success(
        context, AppLocalizations.of(context).partnerDriverSaved);
    Navigator.of(context).pop(true);
  }

  void _showError(ApiResult<Object?> result) => AppSnackbar.error(context,
      result.errorMessage ?? AppLocalizations.of(context).genericError);

  Widget _field(
    DriverField field,
    String label, {
    required int maxLength,
    Key? key,
    TextInputType? keyboard,
    bool isLatin = false,
    String? invalid,
  }) =>
      TextFormField(
        key: key,
        initialValue: _driver.text(field),
        maxLength: maxLength,
        keyboardType: keyboard,
        textDirection: isLatin ? TextDirection.ltr : null,
        decoration: InputDecoration(labelText: label),
        onChanged: (text) => _driver.write(field, text),
        validator: (_) => switch (_driver.problem(field)) {
          null => null,
          DriverProblem.missing =>
            AppLocalizations.of(context).visaFieldRequired,
          DriverProblem.invalid => invalid,
        },
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _driver,
        builder: (context, _) => _sheet(context),
      );

  Widget _sheet(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: _driver.isLoading
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              : Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppSectionTitle(l10n.partnerAssignDriver),
                      const SizedBox(height: 14),
                      _field(DriverField.name, l10n.partnerDriverName,
                          key: const ValueKey('driver-name'), maxLength: 120),
                      _field(DriverField.phone, l10n.partnerDriverPhone,
                          key: const ValueKey('driver-phone'),
                          maxLength: 32,
                          keyboard: TextInputType.phone,
                          isLatin: true,
                          invalid: l10n.partnerDriverPhoneInvalid),
                      _field(DriverField.plate, l10n.partnerVehiclePlate,
                          key: const ValueKey('driver-plate'),
                          maxLength: 20,
                          isLatin: true),
                      _field(DriverField.color, l10n.partnerVehicleColor,
                          maxLength: 40),
                      _field(DriverField.photo, l10n.partnerDriverPhotoUrl,
                          maxLength: 2048,
                          keyboard: TextInputType.url,
                          isLatin: true,
                          invalid: l10n.partnerDriverPhotoInvalid),
                      const SizedBox(height: 12),
                      AppButton(
                        key: const ValueKey('driver-save'),
                        loading: _driver.isSaving,
                        onPressed: _driver.isSaving ? null : _save,
                        child: Text(l10n.save),
                      ),
                      if (_driver.isAssigned) ...[
                        const SizedBox(height: 8),
                        AppButton(
                          variant: AppButtonVariant.secondary,
                          onPressed: _driver.isSaving
                              ? null
                              : () => _close(_driver.remove()),
                          child: Text(l10n.partnerDriverRemove),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

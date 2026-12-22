import 'package:flutter/material.dart';

import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';

/// The ride id in a partner reservation id such as "transfer-42".
int? transferIdFromReservation(String reservationId) {
  final match = RegExp(r'^transfer-(\d+)$').firstMatch(reservationId);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Lets a taxi partner set the driver and car of one ride. The customer sees
/// these details on the ride screen; an empty name removes the driver.
class TransferDriverSheet extends StatefulWidget {
  final int transferId;
  const TransferDriverSheet({super.key, required this.transferId});

  static Future<bool?> show(BuildContext context, int transferId) =>
      showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (_) => TransferDriverSheet(transferId: transferId),
      );

  @override
  State<TransferDriverSheet> createState() => _TransferDriverSheetState();
}

class _TransferDriverSheetState extends State<TransferDriverSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _plate = TextEditingController();
  final _color = TextEditingController();
  final _photo = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _plate, _color, _photo]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final result = await ApiService.instance.getTransferDriver(widget.transferId);
    if (!mounted) return;
    if (result.isSuccess) {
      final d = result.data!;
      String v(String key) => (d[key] ?? '').toString();
      _name.text = v('driver_name');
      _phone.text = v('driver_phone');
      _plate.text = v('vehicle_plate');
      _color.text = v('vehicle_color');
      _photo.text = v('driver_photo_url');
    } else {
      AppSnackbar.error(
          context, result.errorMessage ?? AppLocalizations.of(context).genericError);
    }
    setState(() => _loading = false);
  }

  Future<void> _save({bool remove = false}) async {
    if (!remove && !(_form.currentState?.validate() ?? false)) return;
    final l10n = AppLocalizations.of(context);
    setState(() => _saving = true);
    final result = await ApiService.instance.assignTransferDriver(
      widget.transferId,
      driverName: remove ? '' : _name.text.trim(),
      driverPhone: remove ? '' : _phone.text.trim(),
      vehiclePlate: remove ? '' : _plate.text.trim(),
      vehicleColor: remove ? '' : _color.text.trim(),
      driverPhotoUrl: remove ? '' : _photo.text.trim(),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (result.isFailure) {
      AppSnackbar.error(context, result.errorMessage ?? l10n.genericError);
      return;
    }
    AppSnackbar.success(context, l10n.partnerDriverSaved);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String? required(String? value) =>
        (value ?? '').trim().isEmpty ? l10n.visaFieldRequired : null;
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: _loading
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
                      TextFormField(
                        key: const ValueKey('driver-name'),
                        controller: _name,
                        maxLength: 120,
                        decoration:
                            InputDecoration(labelText: l10n.partnerDriverName),
                        validator: required,
                      ),
                      TextFormField(
                        key: const ValueKey('driver-phone'),
                        controller: _phone,
                        maxLength: 32,
                        keyboardType: TextInputType.phone,
                        textDirection: TextDirection.ltr,
                        decoration:
                            InputDecoration(labelText: l10n.partnerDriverPhone),
                        validator: (value) {
                          final text = (value ?? '').trim();
                          if (text.isEmpty) return l10n.visaFieldRequired;
                          return RegExp(r'^\+?[0-9 ()-]{6,20}$').hasMatch(text)
                              ? null
                              : l10n.partnerDriverPhoneInvalid;
                        },
                      ),
                      TextFormField(
                        key: const ValueKey('driver-plate'),
                        controller: _plate,
                        maxLength: 20,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                            labelText: l10n.partnerVehiclePlate),
                        validator: required,
                      ),
                      TextFormField(
                        controller: _color,
                        maxLength: 40,
                        decoration: InputDecoration(
                            labelText: l10n.partnerVehicleColor),
                      ),
                      TextFormField(
                        controller: _photo,
                        maxLength: 2048,
                        keyboardType: TextInputType.url,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                            labelText: l10n.partnerDriverPhotoUrl),
                        validator: (value) {
                          final text = (value ?? '').trim();
                          return text.isEmpty || text.startsWith('https://')
                              ? null
                              : l10n.partnerDriverPhotoInvalid;
                        },
                      ),
                      const SizedBox(height: 12),
                      AppButton(
                        key: const ValueKey('driver-save'),
                        loading: _saving,
                        onPressed: _saving ? null : _save,
                        child: Text(l10n.save),
                      ),
                      if (_name.text.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        AppButton(
                          variant: AppButtonVariant.secondary,
                          onPressed:
                              _saving ? null : () => _save(remove: true),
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

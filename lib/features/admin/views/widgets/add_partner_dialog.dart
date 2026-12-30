import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../view_models/admin_partners_view_model.dart';

typedef NewPartner = ({String name, String email, String serviceType});

/// Asks for a partner company; pops with a [NewPartner].
class AddPartnerDialog extends StatefulWidget {
  const AddPartnerDialog({super.key});

  @override
  State<AddPartnerDialog> createState() => _AddPartnerDialogState();
}

class _AddPartnerDialogState extends State<AddPartnerDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  String _serviceType = 'airline';

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final services = <String, String>{
      'airline': l10n.adminServiceAirline,
      'hotel': l10n.adminServiceHotel,
      'car': l10n.adminServiceCar,
      'transfer': l10n.adminServiceTransfer,
      'travel': l10n.adminServiceTravel,
    };
    return AlertDialog(
      title: Text(l10n.adminAddPartner),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.adminPartnerExistingAccountHint,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 255,
                  decoration: InputDecoration(
                    labelText: l10n.adminPartnerName,
                    prefixIcon: const Icon(Icons.business_outlined),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? l10n.adminRequiredField
                      : null,
                ),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: l10n.adminPartnerEmail,
                    prefixIcon: const Icon(Icons.email_outlined),
                  ),
                  validator: (value) =>
                      AdminPartnersViewModel.isEmail(value ?? '')
                          ? null
                          : l10n.adminInvalidEmail,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _serviceType,
                  decoration: InputDecoration(
                    labelText: l10n.adminPartnerService,
                    prefixIcon: const Icon(Icons.category_outlined),
                  ),
                  items: services.entries
                      .map((entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _serviceType = value);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        AppButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
          variant: AppButtonVariant.text,
        ),
        AppButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              (
                name: _name.text.trim(),
                email: _email.text.trim(),
                serviceType: _serviceType,
              ),
            );
          },
          child: Text(l10n.adminAddPartner),
          expand: false,
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../../core/security/no_screenshot_mixin.dart';
import '../../../global_widgets/nationality_field.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/customer_request.dart';
import '../view_models/passport_form_view_model.dart';
import 'widgets/request_widgets.dart';

/// Sends a passport to the administrator; pops true once it was stored.
class PassportFormScreen extends StatefulWidget {
  const PassportFormScreen({super.key, this.previous});

  /// Fills the form, so a rejected passport only needs its mistake corrected.
  final PassportRequest? previous;

  @override
  State<PassportFormScreen> createState() => _PassportFormScreenState();
}

class _PassportFormScreenState extends State<PassportFormScreen>
    with NoScreenshotMixin {
  late final _viewModel = PassportFormViewModel(previous: widget.previous);
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: _viewModel.fullName);
  late final _nationality = TextEditingController(text: _viewModel.nationality);
  late final _number = TextEditingController(text: _viewModel.number);

  @override
  void dispose() {
    _name.dispose();
    _nationality.dispose();
    _number.dispose();
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    // Shows what is wrong beside each field; the view model decides.
    _formKey.currentState!.validate();
    final stored = await _viewModel.send(
      fullName: _name.text,
      nationality: _nationality.text,
      number: _number.text,
    );
    if (stored && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _viewModel,
        builder: (context, _) => _page(context),
      );

  Widget _page(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final form = _viewModel;
    final reason = form.rejectedBecause;
    final error = form.photoFailed ? l10n.announcementImageFailed : form.error;
    FormFieldValidator<String> check(PassportField kind) =>
        (value) => switch (kind.problem(value ?? '')) {
              FieldProblem.missing => l10n.visaFieldRequired,
              FieldProblem.tooLong => l10n.errorCheckInput,
              null => null,
            };
    Widget field(
            TextEditingController controller, String label, PassportField kind,
            {TextDirection? direction}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TextFormField(
            controller: controller,
            textDirection: direction,
            decoration: InputDecoration(labelText: label),
            validator: check(kind),
          ),
        );
    String? required(bool missing) => missing ? l10n.visaFieldRequired : null;
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.passportTitle)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (reason.isNotEmpty) ...[
              Text(
                l10n.visaRejectedReason(reason),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.5,
                  fontWeight: FontWeight.w700,
                  color: context.uiDanger,
                ),
              ),
              const SizedBox(height: 16),
            ],
            field(_name, l10n.visaFullName, PassportField.fullName),
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: NationalityField(
                controller: _nationality,
                decoration: InputDecoration(labelText: l10n.visaNationality),
                validator: check(PassportField.nationality),
              ),
            ),
            field(_number, l10n.visaPassportNumber, PassportField.number,
                direction: TextDirection.ltr),
            RequestDateField(
              key: const ValueKey('passport-born'),
              label: l10n.visaDateOfBirth,
              value: form.born,
              first: DateTime(today.year - 110),
              last: today.subtract(const Duration(days: 1)),
              initial: DateTime(today.year - 30),
              error: required(form.bornMissing),
              onPicked: (date) => form.born = date,
            ),
            RequestDateField(
              key: const ValueKey('passport-expiry'),
              label: l10n.visaPassportExpiry,
              value: form.expiry,
              first: DateTime(today.year - 20),
              last: DateTime(today.year + 20),
              initial: today,
              error: required(form.expiryMissing),
              onPicked: (date) => form.expiry = date,
            ),
            AppButton.icon(
              key: const ValueKey('passport-photo'),
              onPressed: form.choosePhoto,
              icon: Icon(form.hasPhoto
                  ? Icons.check_circle_outline_rounded
                  : Icons.add_photo_alternate_outlined),
              label: Text(form.hasPhoto
                  ? l10n.passportPhotoAdded
                  : l10n.passportPhotoAdd),
              variant: AppButtonVariant.secondary,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.passportPhotoHint,
              style:
                  TextStyle(fontSize: 13, height: 1.5, color: context.uiMuted),
            ),
            const SizedBox(height: 24),
            if (error != null) ...[
              Text(error,
                  style: TextStyle(fontSize: 14, color: context.uiDanger)),
              const SizedBox(height: 12),
            ],
            AppButton(
              key: const ValueKey('passport-send'),
              onPressed: _send,
              loading: form.isSending,
              child: Text(l10n.requestSend),
            ),
          ],
        ),
      ),
    );
  }
}

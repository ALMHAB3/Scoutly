import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/security/no_screenshot_mixin.dart';
import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/customer_request.dart';
import '../widgets/request_widgets.dart';

/// The customer's passport: what the administrator decided about it, and the
/// form to add or correct it.
class PassportScreen extends StatefulWidget {
  const PassportScreen({super.key});

  @override
  State<PassportScreen> createState() => _PassportScreenState();
}

class _PassportScreenState extends State<PassportScreen>
    with NoScreenshotMixin {
  final _list = GlobalKey<RequestListState<PassportRequest>>();
  PassportRequest? _latest;
  bool _loaded = false;

  Future<void> _open() async {
    final sent = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (_) => PassportFormScreen(previous: _latest)));
    if (sent != true || !mounted) return;
    AppSnackbar.success(context, AppLocalizations.of(context).passportSent);
    await _list.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.uiPageBackground,
      appBar: AppBar(title: Text(l10n.passportTitle)),
      body: RequestList<PassportRequest>(
        key: _list,
        loader: () async {
          final result = await ApiService.instance.getPassportRequests();
          if (mounted) {
            setState(() {
              _loaded = result.isSuccess;
              _latest = result.data?.firstOrNull;
            });
          }
          return result;
        },
        icon: Icons.badge_outlined,
        emptyTitle: l10n.passportEmptyTitle,
        emptyBody: l10n.passportEmptyBody,
        itemBuilder: (item, _) => PassportRequestCard(request: item),
      ),
      bottomNavigationBar: !_loaded || _latest?.isPending == true
          ? null
          : SafeArea(
              minimum: const EdgeInsets.all(16),
              child: AppButton(
                key: const ValueKey('passport-add'),
                onPressed: _open,
                child: Text(switch (_latest?.status) {
                  null => l10n.passportAdd,
                  RequestStatus.rejected => l10n.passportFix,
                  _ => l10n.passportUpdate,
                }),
              ),
            ),
    );
  }
}

class PassportRequestCard extends StatelessWidget {
  const PassportRequestCard({super.key, required this.request, this.actions});

  final PassportRequest request;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final expired =
        request.passportExpiry?.isBefore(DateUtils.dateOnly(DateTime.now())) ??
            false;
    return RequestCard(
      title: request.fullName,
      request: request,
      details: [
        (
          l10n.requestCustomer,
          [request.customerName, request.customerEmail]
              .where((text) => text.isNotEmpty)
              .join(' · ')
        ),
        (l10n.visaNationality, request.nationality),
        (l10n.visaPassportNumber, request.passportNumber),
        (l10n.visaDateOfBirth, requestDate(context, request.dateOfBirth)),
        (
          l10n.visaPassportExpiry,
          requestDate(context, request.passportExpiry) +
              (expired ? ' (${l10n.passportExpiredMark})' : '')
        ),
      ],
      actions: actions,
    );
  }
}

/// Sends a passport to the administrator; pops true once it was stored.
class PassportFormScreen extends StatefulWidget {
  const PassportFormScreen({
    super.key,
    this.previous,
    this.pickImage = _pickFromGallery,
  });

  /// Fills the form, so a rejected passport only needs its mistake corrected.
  final PassportRequest? previous;
  final Future<XFile?> Function() pickImage;

  static Future<XFile?> _pickFromGallery() => ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 85,
      );

  @override
  State<PassportFormScreen> createState() => _PassportFormScreenState();
}

class _PassportFormScreenState extends State<PassportFormScreen>
    with NoScreenshotMixin {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
      text: widget.previous?.fullName ?? ApiService.instance.currentUser?.name);
  late final _nationality =
      TextEditingController(text: widget.previous?.nationality);
  late final _number =
      TextEditingController(text: widget.previous?.passportNumber);
  late DateTime? _born = widget.previous?.dateOfBirth;
  late DateTime? _expiry = widget.previous?.passportExpiry;
  XFile? _photo;
  bool _checked = false;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _nationality.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _choosePhoto() async {
    try {
      final photo = await widget.pickImage();
      if (photo != null && mounted) setState(() => _photo = photo);
    } catch (_) {
      if (!mounted) return;
      setState(
          () => _error = AppLocalizations.of(context).announcementImageFailed);
    }
  }

  Future<void> _send() async {
    final valid = _formKey.currentState!.validate();
    setState(() {
      _checked = true;
      _error = null;
    });
    if (!valid || _born == null || _expiry == null) return;
    setState(() => _sending = true);
    final result = await ApiService.instance.addPassport(
      fullName: _name.text.trim(),
      nationality: _nationality.text.trim(),
      passportNumber: _number.text.trim(),
      dateOfBirth: _born!,
      passportExpiry: _expiry!,
      photo: _photo,
    );
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _sending = false;
      _error = result.errorMessage ?? AppLocalizations.of(context).genericError;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final reason = widget.previous?.reviewNote ?? '';
    Widget field(TextEditingController controller, String label, int max,
            {TextDirection? direction}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: TextFormField(
            controller: controller,
            textDirection: direction,
            decoration: InputDecoration(labelText: label),
            validator: (value) => (value ?? '').trim().isEmpty
                ? l10n.visaFieldRequired
                : value!.trim().length > max
                    ? l10n.errorCheckInput
                    : null,
          ),
        );
    String? missing(DateTime? value) =>
        _checked && value == null ? l10n.visaFieldRequired : null;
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
            field(_name, l10n.visaFullName, 255),
            field(_nationality, l10n.visaNationality, 100),
            field(_number, l10n.visaPassportNumber, 30,
                direction: TextDirection.ltr),
            RequestDateField(
              key: const ValueKey('passport-born'),
              label: l10n.visaDateOfBirth,
              value: _born,
              first: DateTime(today.year - 110),
              last: today.subtract(const Duration(days: 1)),
              initial: DateTime(today.year - 30),
              error: missing(_born),
              onPicked: (date) => setState(() => _born = date),
            ),
            RequestDateField(
              key: const ValueKey('passport-expiry'),
              label: l10n.visaPassportExpiry,
              value: _expiry,
              first: DateTime(today.year - 20),
              last: DateTime(today.year + 20),
              initial: today,
              error: missing(_expiry),
              onPicked: (date) => setState(() => _expiry = date),
            ),
            AppButton.icon(
              key: const ValueKey('passport-photo'),
              onPressed: _choosePhoto,
              icon: Icon(_photo == null
                  ? Icons.add_photo_alternate_outlined
                  : Icons.check_circle_outline_rounded),
              label: Text(_photo == null
                  ? l10n.passportPhotoAdd
                  : l10n.passportPhotoAdded),
              variant: AppButtonVariant.secondary,
            ),
            const SizedBox(height: 8),
            Text(
              l10n.passportPhotoHint,
              style:
                  TextStyle(fontSize: 13, height: 1.5, color: context.uiMuted),
            ),
            const SizedBox(height: 24),
            if (_error != null) ...[
              Text(_error!,
                  style: TextStyle(fontSize: 14, color: context.uiDanger)),
              const SizedBox(height: 12),
            ],
            AppButton(
              key: const ValueKey('passport-send'),
              onPressed: _send,
              loading: _sending,
              child: Text(l10n.requestSend),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/announcement_model.dart';
import '../../../home/presentation/widgets/announcement_board.dart';
import '../../view_models/announcement_view_models.dart';

/// Opens the editor; true once the announcement was saved.
Future<bool> showAnnouncementEditor(
  BuildContext context,
  AnnouncementEditorViewModel Function() create,
) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _AnnouncementEditor(create: create),
  );
  if (saved != true) return false;
  if (context.mounted) {
    AppSnackbar.success(
        context, AppLocalizations.of(context).announcementSaved);
  }
  return true;
}

String announcementDay(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(Localizations.localeOf(context).languageCode).format(date);

/// Writes one announcement and saves it; pops true once it is stored, so a
/// failed save never loses what was typed.
class _AnnouncementEditor extends StatefulWidget {
  const _AnnouncementEditor({required this.create});

  final AnnouncementEditorViewModel Function() create;

  @override
  State<_AnnouncementEditor> createState() => _AnnouncementEditorState();
}

class _AnnouncementEditorState extends State<_AnnouncementEditor> {
  final _formKey = GlobalKey<FormState>();
  late final _editor = widget.create();
  late final _titleAr = TextEditingController(text: _editor.item.titleAr);
  late final _title = TextEditingController(text: _editor.item.title);
  late final _bodyAr = TextEditingController(text: _editor.item.bodyAr);
  late final _body = TextEditingController(text: _editor.item.body);
  late final _picture = TextEditingController(text: _editor.pictureLink);
  late final _link = TextEditingController(text: _editor.item.linkUrl);
  late final _order = TextEditingController(text: '${_editor.item.sortOrder}');

  @override
  void dispose() {
    for (final controller in [
      _titleAr,
      _title,
      _bodyAr,
      _body,
      _picture,
      _link,
      _order,
    ]) {
      controller.dispose();
    }
    _editor.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    // Shows what is wrong beside each field; the view model decides.
    _formKey.currentState!.validate();
    final saved = await _editor.save(
      title: _title.text,
      titleAr: _titleAr.text,
      body: _body.text,
      bodyAr: _bodyAr.text,
      link: _link.text,
      order: _order.text,
    );
    if (saved && mounted) Navigator.pop(context, true);
  }

  String? _linkError(String? link, {required bool required}) {
    final l10n = AppLocalizations.of(context);
    return switch (AnnouncementEditorViewModel.linkProblem(link ?? '')) {
      null => null,
      LinkProblem.missing => required ? l10n.partnerRequiredField : null,
      LinkProblem.invalid => l10n.announcementLinkInvalid,
    };
  }

  void _setDay(DateTime? day, {required bool start}) =>
      start ? _editor.startsOn = day : _editor.endsOn = day;

  Widget _offerPicker(AppLocalizations l10n) {
    if (_editor.offersFailed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_editor.offersError ?? l10n.genericError,
              style: TextStyle(fontSize: 14, color: context.uiDanger)),
          AppButton.label(
            text: l10n.retry,
            onPressed: _editor.loadOffers,
            variant: AppButtonVariant.text,
          ),
        ],
      );
    }
    final offers = _editor.offers;
    if (offers == null) return const LinearProgressIndicator();
    final language = Localizations.localeOf(context).languageCode;
    return DropdownButtonFormField<String>(
      key: const ValueKey('announcement-offer'),
      initialValue: _editor.chosenOffer,
      isExpanded: true,
      decoration: InputDecoration(labelText: l10n.announcementOffer),
      items: [
        for (final offer in offers)
          DropdownMenuItem(
            value: offer.id,
            child: Text(offer.displayTitle(language),
                overflow: TextOverflow.ellipsis),
          ),
      ],
      validator: (value) =>
          value == null ? l10n.announcementOfferRequired : null,
      onChanged: (value) => _editor.offerId = value!,
    );
  }

  /// The picture as customers will see it, or the ways to add one.
  Widget _imageSection(AppLocalizations l10n) {
    final shown = _editor.shownPicture;
    final error = switch (_editor.pictureProblem) {
      null => null,
      PictureProblem.unreadable => l10n.announcementImageFailed,
      PictureProblem.refused => _editor.serverPictureError ?? l10n.genericError,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.announcementImage,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: context.uiInk,
          ),
        ),
        const SizedBox(height: 8),
        if (shown != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AppNetworkImage(
              url: shown,
              fallbackIcon: Icons.broken_image_outlined,
              height: 160,
            ),
          ),
          const SizedBox(height: 8),
        ],
        AppButton.icon(
          onPressed: _editor.choosePicture,
          loading: _editor.isUploading,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(shown == null
              ? l10n.announcementImagePick
              : l10n.announcementImageReplace),
          variant: AppButtonVariant.secondary,
        ),
        if (shown != null)
          AppButton.icon(
            onPressed: _editor.isUploading
                ? null
                : () {
                    _editor.removePicture();
                    _picture.clear();
                  },
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(l10n.announcementImageRemove),
            variant: AppButtonVariant.text,
          ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error, style: TextStyle(color: context.uiDanger, fontSize: 14)),
        ],
        const SizedBox(height: 16),
        if (!_editor.hasUpload)
          _field(
            _picture,
            l10n.announcementImageLink,
            direction: TextDirection.ltr,
            keyboard: TextInputType.url,
            helper: l10n.announcementImageHint,
            validator: (value) => _linkError(value, required: false),
            onChanged: (link) => _editor.pictureLink = link,
          ),
      ],
    );
  }

  Future<void> _pickDate({required bool start}) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final current = start ? _editor.startsOn : _editor.endsOn;
    final earliest = start ? null : _editor.startsOn;
    final first = [earliest ?? today, if (current != null) current]
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? earliest ?? today,
      firstDate: first,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (picked == null || !mounted) return;
    _setDay(picked, start: start);
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
    int lines = 1,
    int? maxLength,
    TextDirection? direction,
    TextInputType? keyboard,
    String? helper,
    ValueChanged<String>? onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextFormField(
          controller: controller,
          onChanged: onChanged,
          validator: validator,
          minLines: lines,
          maxLines: lines,
          maxLength: maxLength,
          textDirection: direction,
          keyboardType: keyboard,
          decoration: InputDecoration(
            labelText: label,
            helperText: helper,
            helperMaxLines: 3,
            errorMaxLines: 3,
          ),
        ),
      );

  Widget _dateRow(String label, DateTime? value, {required bool start}) => Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(fontSize: 13, color: context.uiMuted)),
                Text(
                  value == null
                      ? AppLocalizations.of(context).announcementNoLimit
                      : announcementDay(context, value),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: context.uiInk,
                  ),
                ),
              ],
            ),
          ),
          if (value != null)
            IconButton(
              tooltip: AppLocalizations.of(context).announcementClearDate,
              onPressed: () => _setDay(null, start: start),
              icon: const Icon(Icons.close_rounded),
            ),
          IconButton(
            tooltip: label,
            onPressed: () => _pickDate(start: start),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _editor,
        builder: (context, _) => _dialog(context),
      );

  Widget _dialog(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = switch (_editor.problem) {
      null => null,
      AnnouncementProblem.checkInput => l10n.errorCheckInput,
      AnnouncementProblem.dates => l10n.announcementDatesInvalid,
      AnnouncementProblem.refused => _editor.serverError ?? l10n.genericError,
    };
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _editor.isNew
                          ? l10n.announcementAdd
                          : l10n.announcementEdit,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.partnerCancel,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _field(
                        _titleAr,
                        l10n.announcementTitleArabic,
                        maxLength: 120,
                        direction: TextDirection.rtl,
                        helper: l10n.announcementTitleHint,
                        validator: (value) => (value ?? '').trim().isEmpty &&
                                _title.text.trim().isEmpty
                            ? l10n.partnerRequiredField
                            : null,
                      ),
                      _field(_title, l10n.announcementTitleEnglish,
                          maxLength: 120, direction: TextDirection.ltr),
                      _field(_bodyAr, l10n.announcementBodyArabic,
                          lines: 3,
                          maxLength: 1000,
                          direction: TextDirection.rtl),
                      _field(_body, l10n.announcementBodyEnglish,
                          lines: 3,
                          maxLength: 1000,
                          direction: TextDirection.ltr),
                      _imageSection(l10n),
                      DropdownButtonFormField<AnnouncementTarget>(
                        initialValue: _editor.target,
                        isExpanded: true,
                        decoration:
                            InputDecoration(labelText: l10n.announcementTarget),
                        items: [
                          for (final target in AnnouncementTarget.values)
                            DropdownMenuItem(
                              value: target,
                              child:
                                  Text(announcementTargetLabel(l10n, target)),
                            ),
                        ],
                        onChanged: (value) => _editor.target = value!,
                      ),
                      const SizedBox(height: 16),
                      if (_editor.target == AnnouncementTarget.offer) ...[
                        _offerPicker(l10n),
                        const SizedBox(height: 16),
                      ],
                      if (_editor.target == AnnouncementTarget.url)
                        _field(
                          _link,
                          l10n.announcementLink,
                          direction: TextDirection.ltr,
                          keyboard: TextInputType.url,
                          validator: (value) =>
                              _linkError(value, required: true),
                        ),
                      _dateRow(l10n.announcementStartsOn, _editor.startsOn,
                          start: true),
                      const SizedBox(height: 8),
                      _dateRow(l10n.announcementEndsOn, _editor.endsOn,
                          start: false),
                      const SizedBox(height: 16),
                      _field(
                        _order,
                        l10n.announcementOrder,
                        keyboard: TextInputType.number,
                        helper: l10n.announcementOrderHint,
                        validator: (value) =>
                            AnnouncementEditorViewModel.isOrder(value ?? '')
                                ? null
                                : l10n.partnerInvalidServiceField,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.announcementActive),
                        value: _editor.isActive,
                        onChanged: (value) => _editor.isActive = value,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null) ...[
                    Text(
                      error,
                      style: TextStyle(color: context.uiDanger, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                  ],
                  AppButton(
                    onPressed: _editor.isUploading ? null : _save,
                    loading: _editor.isSaving,
                    child: Text(l10n.announcementSave),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

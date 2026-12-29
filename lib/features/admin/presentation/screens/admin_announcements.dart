import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../core/services/api_service.dart';
import '../../../../global_widgets/app_network_image.dart';
import '../../../../global_widgets/app_snackbar.dart';
import '../../../../global_widgets/confirm_dialog.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/announcement_model.dart';
import '../../../../models/travel_package_model.dart';
import '../../../home/presentation/widgets/announcement_board.dart';

/// Catalog tab where the admin writes the home screen's announcements.
class AdminAnnouncements extends StatefulWidget {
  const AdminAnnouncements({super.key, this.pickImage = _pickFromGallery});

  /// Asks for a picture from the device; null when none was chosen.
  final Future<XFile?> Function() pickImage;

  /// Made smaller on the device: the board never shows it wider than this.
  static Future<XFile?> _pickFromGallery() => ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );

  @override
  State<AdminAnnouncements> createState() => AdminAnnouncementsState();
}

class AdminAnnouncementsState extends State<AdminAnnouncements> {
  List<Announcement> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await ApiService.instance.getAdminAnnouncements();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _items = result.data ?? [];
      _error = result.isFailure ? result.errorMessage : null;
    });
  }

  Future<void> _edit([Announcement? item]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AnnouncementEditor(
        item: item,
        pickImage: widget.pickImage,
      ),
    );
    if (saved != true || !mounted) return;
    AppSnackbar.success(
        context, AppLocalizations.of(context).announcementSaved);
    await reload();
  }

  Future<void> _delete(Announcement item) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showAppConfirmDialog(
      context,
      title: l10n.announcementDeleteTitle,
      message: l10n.adminDeleteConfirmation,
      confirmLabel: l10n.adminDelete,
      isDanger: true,
    );
    if (!confirmed || !mounted) return;
    final result = await ApiService.instance.deleteAdminAnnouncement(item.id);
    if (!mounted) return;
    if (result.isFailure) {
      AppSnackbar.error(context, result.errorMessage ?? l10n.genericError);
      return;
    }
    AppSnackbar.success(context, l10n.announcementDeleted);
    await reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: context.uiPrimary));
    }
    if (_error != null) {
      return AppEmptyState(
        icon: Icons.error_outline_rounded,
        title: _error!,
        isError: true,
        actions: [
          AppButton(onPressed: reload, child: Text(l10n.adminRefresh)),
        ],
      );
    }
    final add = AppButton.icon(
      onPressed: () => _edit(),
      icon: const Icon(Icons.add_rounded),
      label: Text(l10n.announcementAdd),
      expand: false,
    );
    if (_items.isEmpty) {
      return AppEmptyState(
        icon: Icons.campaign_outlined,
        title: l10n.announcementEmptyTitle,
        body: l10n.announcementEmptyBody,
        actions: [add],
      );
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Align(alignment: AlignmentDirectional.centerEnd, child: add),
          const SizedBox(height: 16),
          for (final item in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _AdminAnnouncementCard(
                item: item,
                onEdit: () => _edit(item),
                onDelete: () => _delete(item),
              ),
            ),
        ],
      ),
    );
  }
}

String _day(BuildContext context, DateTime date) =>
    DateFormat.yMMMd(Localizations.localeOf(context).languageCode).format(date);

class _AdminAnnouncementCard extends StatelessWidget {
  const _AdminAnnouncementCard({
    required this.item,
    required this.onEdit,
    required this.onDelete,
  });

  final Announcement item;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final language = Localizations.localeOf(context).languageCode;
    final (icon, label, color) = switch (item.status) {
      'live' => (
          Icons.visibility_outlined,
          l10n.announcementStatusLive,
          context.uiSuccess
        ),
      'scheduled' => (
          Icons.schedule_rounded,
          l10n.announcementStatusScheduled,
          context.uiWarning
        ),
      'ended' => (
          Icons.event_busy_outlined,
          l10n.announcementStatusEnded,
          context.uiMuted
        ),
      _ => (
          Icons.visibility_off_outlined,
          l10n.announcementStatusHidden,
          context.uiMuted
        ),
    };
    final dates = [
      if (item.startsOn != null)
        '${l10n.announcementStartsOn}: ${_day(context, item.startsOn!)}',
      if (item.endsOn != null)
        '${l10n.announcementEndsOn}: ${_day(context, item.endsOn!)}',
    ].join('\n');
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AppNetworkImage(
                  url: ApiService.absoluteUrl(item.imageUrl),
                  fallbackIcon: Icons.campaign_outlined,
                  width: 72,
                  height: 72,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.displayTitle(language),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: context.uiInk,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(icon, size: 16, color: color),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (dates.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        dates,
                        style: TextStyle(fontSize: 13, color: context.uiMuted),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              AppButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: Text(l10n.adminDelete),
                variant: AppButtonVariant.text,
              ),
              AppButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined),
                label: Text(l10n.announcementEdit),
                variant: AppButtonVariant.secondary,
                expand: false,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Writes one announcement and saves it; pops true once it is stored, so a
/// failed save never loses what was typed.
class _AnnouncementEditor extends StatefulWidget {
  const _AnnouncementEditor({this.item, required this.pickImage});

  final Announcement? item;
  final Future<XFile?> Function() pickImage;

  @override
  State<_AnnouncementEditor> createState() => _AnnouncementEditorState();
}

class _AnnouncementEditorState extends State<_AnnouncementEditor> {
  final _formKey = GlobalKey<FormState>();
  late final _item = widget.item ?? const Announcement();
  late final _titleAr = TextEditingController(text: _item.titleAr);
  late final _title = TextEditingController(text: _item.title);
  late final _bodyAr = TextEditingController(text: _item.bodyAr);
  late final _body = TextEditingController(text: _item.body);
  late final _image = TextEditingController(
      text: _item.imageUrl.startsWith('/') ? '' : _item.imageUrl);

  /// Address of the uploaded picture; empty when a link (or none) is used.
  late String _uploaded = _item.imageUrl.startsWith('/') ? _item.imageUrl : '';
  bool _uploading = false;
  String? _imageError;
  late final _link = TextEditingController(text: _item.linkUrl);
  late final _order = TextEditingController(text: '${_item.sortOrder}');
  late AnnouncementTarget _target = _item.target;
  late String? _offerId = _item.offerId.isEmpty ? null : _item.offerId;
  late DateTime? _startsOn = _item.startsOn;
  late DateTime? _endsOn = _item.endsOn;
  late bool _active = _item.isActive;
  List<TravelPackage> _offers = [];
  bool _offersLoading = false;
  String? _offersError;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_target == AnnouncementTarget.offers) _loadOffers();
  }

  Future<void> _loadOffers() async {
    if (_offersLoading) return;
    setState(() {
      _offersLoading = true;
      _offersError = null;
    });
    final result = await ApiService.instance.getAdminOffers();
    if (!mounted) return;
    setState(() {
      _offersLoading = false;
      _offers = result.data ?? [];
      _offersError =
          result.isFailure ? result.errorMessage ?? 'load_failed' : null;
      if (!_offers.any((offer) => offer.id == _offerId)) _offerId = null;
    });
  }

  @override
  void dispose() {
    for (final controller in [
      _titleAr,
      _title,
      _bodyAr,
      _body,
      _image,
      _link,
      _order,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _offerSelection(AppLocalizations l10n) {
    if (_offersLoading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Text(l10n.announcementOffersLoading),
          ],
        ),
      );
    }
    if (_offersError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.announcementOffersLoadFailed,
              style: TextStyle(color: context.uiDanger)),
          TextButton.icon(
            onPressed: _loadOffers,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(l10n.adminRefresh),
          ),
        ],
      );
    }
    if (_offers.isEmpty) {
      return Text(
        l10n.announcementNoActiveOffers,
        style: TextStyle(color: context.uiMuted),
      );
    }
    final language = Localizations.localeOf(context).languageCode;
    return DropdownButtonFormField<String>(
      initialValue:
          _offers.any((offer) => offer.id == _offerId) ? _offerId : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: l10n.announcementLinkedOffer,
        helperText: l10n.announcementLinkedOfferHint,
      ),
      validator: (value) =>
          value == null ? l10n.announcementOfferRequired : null,
      items: [
        for (final offer in _offers)
          DropdownMenuItem(
            value: offer.id,
            child: Text(
              '${offer.displayTitle(language)} · ${offer.displayLocation(language)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) => setState(() => _offerId = value),
    );
  }

  Future<void> _chooseImage() async {
    final l10n = AppLocalizations.of(context);
    final XFile? photo;
    try {
      photo = await widget.pickImage();
    } catch (_) {
      if (mounted) setState(() => _imageError = l10n.announcementImageFailed);
      return;
    }
    if (photo == null || !mounted) return;
    setState(() {
      _uploading = true;
      _imageError = null;
    });
    final result = await ApiService.instance.uploadAnnouncementImage(photo);
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (result.data case final url?) {
        _uploaded = url;
      } else {
        _imageError = result.errorMessage ?? l10n.genericError;
      }
    });
  }

  /// The picture as customers will see it, or the ways to add one.
  Widget _imageSection(AppLocalizations l10n) {
    final link = _image.text.trim();
    final shown = _uploaded.isNotEmpty
        ? _uploaded
        : _https(link, required: true) == null
            ? link
            : '';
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
        if (shown.isNotEmpty) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AppNetworkImage(
              url: ApiService.absoluteUrl(shown),
              fallbackIcon: Icons.broken_image_outlined,
              height: 160,
            ),
          ),
          const SizedBox(height: 8),
        ],
        AppButton.icon(
          onPressed: _chooseImage,
          loading: _uploading,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(shown.isEmpty
              ? l10n.announcementImagePick
              : l10n.announcementImageReplace),
          variant: AppButtonVariant.secondary,
        ),
        if (shown.isNotEmpty)
          AppButton.icon(
            onPressed: _uploading
                ? null
                : () => setState(() {
                      _uploaded = '';
                      _image.clear();
                    }),
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text(l10n.announcementImageRemove),
            variant: AppButtonVariant.text,
          ),
        if (_imageError != null) ...[
          const SizedBox(height: 8),
          Text(_imageError!,
              style: TextStyle(color: context.uiDanger, fontSize: 14)),
        ],
        const SizedBox(height: 16),
        if (_uploaded.isEmpty)
          _field(
            _image,
            l10n.announcementImageLink,
            direction: TextDirection.ltr,
            keyboard: TextInputType.url,
            helper: l10n.announcementImageHint,
            validator: (value) => _https(value, required: false),
            onChanged: (_) => setState(() {}),
          ),
      ],
    );
  }

  Future<void> _pickDate({required bool start}) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final current = start ? _startsOn : _endsOn;
    final earliest = start ? null : _startsOn;
    final first = [earliest ?? today, if (current != null) current]
        .reduce((a, b) => a.isBefore(b) ? a : b);
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? earliest ?? today,
      firstDate: first,
      lastDate: DateTime(today.year + 5, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() => start ? _startsOn = picked : _endsOn = picked);
  }

  String? _https(String? value, {required bool required}) {
    final l10n = AppLocalizations.of(context);
    final text = value?.trim() ?? '';
    if (text.isEmpty) return required ? l10n.partnerRequiredField : null;
    final uri = Uri.tryParse(text);
    return uri == null || uri.scheme != 'https' || uri.host.isEmpty
        ? l10n.announcementLinkInvalid
        : null;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final valid = _formKey.currentState!.validate();
    final missingOffer = _target == AnnouncementTarget.offers &&
        (_offerId == null || !_offers.any((offer) => offer.id == _offerId));
    final badDates =
        _startsOn != null && _endsOn != null && _endsOn!.isBefore(_startsOn!);
    setState(() => _error = badDates
        ? l10n.announcementDatesInvalid
        : missingOffer
            ? l10n.announcementOfferRequired
            : valid
                ? null
                : l10n.errorCheckInput);
    if (!valid || badDates || missingOffer) return;
    setState(() => _saving = true);
    final result = await ApiService.instance.saveAdminAnnouncement(
      Announcement(
        id: _item.id,
        title: _title.text.trim(),
        titleAr: _titleAr.text.trim(),
        body: _body.text.trim(),
        bodyAr: _bodyAr.text.trim(),
        imageUrl: _uploaded.isNotEmpty ? _uploaded : _image.text.trim(),
        target: _target,
        offerId: _target == AnnouncementTarget.offers ? _offerId! : '',
        linkUrl: _target == AnnouncementTarget.url ? _link.text.trim() : '',
        startsOn: _startsOn,
        endsOn: _endsOn,
        isActive: _active,
        sortOrder: int.tryParse(_order.text.trim()) ?? 0,
      ),
    );
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      _error = result.errorMessage ?? l10n.genericError;
    });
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
                      : _day(context, value),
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
              onPressed: () =>
                  setState(() => start ? _startsOn = null : _endsOn = null),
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
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
                      widget.item == null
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
                        initialValue: _target,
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
                        onChanged: (value) {
                          if (value == null) return;
                          setState(() {
                            _target = value;
                            if (value != AnnouncementTarget.offers) {
                              _offerId = null;
                            }
                          });
                          if (value == AnnouncementTarget.offers) {
                            _loadOffers();
                          }
                        },
                      ),
                      const SizedBox(height: 16),
                      if (_target == AnnouncementTarget.offers)
                        _offerSelection(l10n),
                      if (_target == AnnouncementTarget.offers)
                        const SizedBox(height: 16),
                      if (_target == AnnouncementTarget.url)
                        _field(
                          _link,
                          l10n.announcementLink,
                          direction: TextDirection.ltr,
                          keyboard: TextInputType.url,
                          validator: (value) => _https(value, required: true),
                        ),
                      _dateRow(l10n.announcementStartsOn, _startsOn,
                          start: true),
                      const SizedBox(height: 8),
                      _dateRow(l10n.announcementEndsOn, _endsOn, start: false),
                      const SizedBox(height: 16),
                      _field(
                        _order,
                        l10n.announcementOrder,
                        keyboard: TextInputType.number,
                        helper: l10n.announcementOrderHint,
                        validator: (value) =>
                            int.tryParse(value?.trim() ?? '') == null
                                ? l10n.partnerInvalidServiceField
                                : null,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.announcementActive),
                        value: _active,
                        onChanged: (value) => setState(() => _active = value),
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
                  if (_error != null) ...[
                    Text(
                      _error!,
                      style: TextStyle(color: context.uiDanger, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                  ],
                  AppButton(
                    onPressed: _uploading ? null : _save,
                    loading: _saving,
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

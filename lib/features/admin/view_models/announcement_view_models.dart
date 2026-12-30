import 'dart:async';

import 'package:image_picker/image_picker.dart';

import '../../../core/mvvm/list_view_model.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/announcement_model.dart';
import '../../../models/travel_package_model.dart';
import '../data/admin_catalog_repository.dart';
import '../data/announcements_repository.dart';

/// The home screen's announcements, for the administrator.
class AdminAnnouncementsViewModel extends ListViewModel<Announcement> {
  AdminAnnouncementsViewModel({
    AnnouncementsRepository announcements = const AnnouncementsRepository(),
  })  : _announcements = announcements,
        super(announcements.all);

  final AnnouncementsRepository _announcements;

  /// The full link of an announcement's picture.
  String pictureUrl(String address) => _announcements.pictureUrl(address);

  Future<ApiResult<void>> delete(String id) async {
    final result = await _announcements.delete(id);
    if (result.isSuccess && !isDisposed) unawaited(reload());
    return result;
  }
}

enum LinkProblem { missing, invalid }

/// [refused]: see `serverPictureError`.
enum PictureProblem { unreadable, refused }

/// [refused]: see `serverError`.
enum AnnouncementProblem { checkInput, dates, refused }

/// Writes one announcement.
class AnnouncementEditorViewModel extends ViewModel {
  AnnouncementEditorViewModel({
    this.item = const Announcement(),
    AnnouncementsRepository announcements = const AnnouncementsRepository(),
    AdminCatalogRepository catalog = const AdminCatalogRepository(),
    Future<XFile?> Function() pickPicture = _fromGallery,
  })  : _announcements = announcements,
        _catalog = catalog,
        _pickPicture = pickPicture,
        _target = item.target,
        _offerId = item.offerId,
        _startsOn = item.startsOn,
        _endsOn = item.endsOn,
        _active = item.isActive {
    if (item.imageUrl.startsWith('/')) {
      _uploaded = item.imageUrl;
    } else {
      _pictureLink = item.imageUrl;
    }
    if (_target == AnnouncementTarget.offer) unawaited(loadOffers());
  }

  /// Made smaller on the device: the board never shows it wider than this.
  static Future<XFile?> _fromGallery() => ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );

  final Announcement item;
  final AnnouncementsRepository _announcements;
  final AdminCatalogRepository _catalog;
  final Future<XFile?> Function() _pickPicture;

  bool get isNew => item.id.isEmpty;

  void _change(void Function() change) {
    change();
    notifyListeners();
  }

  // ---- Picture ----

  /// Address of the uploaded picture; empty when a link (or none) is used.
  String _uploaded = '';
  bool get hasUpload => _uploaded.isNotEmpty;

  String get pictureLink => _pictureLink;
  String _pictureLink = '';
  set pictureLink(String link) => _change(() => _pictureLink = link);

  /// The picture as customers will see it; null without a usable one.
  String? get shownPicture => hasUpload
      ? _announcements.pictureUrl(_uploaded)
      : linkProblem(_pictureLink) == null
          ? _pictureLink.trim()
          : null;

  bool get isUploading => _uploading;
  bool _uploading = false;

  PictureProblem? get pictureProblem => _pictureProblem;
  PictureProblem? _pictureProblem;

  String? get serverPictureError => _serverPictureError;
  String? _serverPictureError;

  Future<void> choosePicture() async {
    final XFile? picture;
    try {
      picture = await _pickPicture();
    } catch (_) {
      _change(() => _pictureProblem = PictureProblem.unreadable);
      return;
    }
    if (picture == null || isDisposed) return;
    _change(() {
      _uploading = true;
      _pictureProblem = null;
    });
    final result = await _announcements.uploadPicture(picture);
    _change(() {
      _uploading = false;
      if (result.data case final address?) {
        _uploaded = address;
      } else {
        _pictureProblem = PictureProblem.refused;
        _serverPictureError = result.errorMessage;
      }
    });
  }

  void removePicture() => _change(() {
        _uploaded = '';
        _pictureLink = '';
      });

  // ---- Where the button leads ----

  AnnouncementTarget get target => _target;
  AnnouncementTarget _target;
  set target(AnnouncementTarget target) {
    _change(() => _target = target);
    if (target == AnnouncementTarget.offer && _offers == null) {
      unawaited(loadOffers());
    }
  }

  String _offerId;
  set offerId(String id) => _change(() => _offerId = id);

  /// Null until they are read.
  List<TravelPackage>? get offers => _offers;
  List<TravelPackage>? _offers;

  bool get offersFailed => _offersFailed;
  bool _offersFailed = false;

  String? get offersError => _offersError;
  String? _offersError;

  /// Null when none is chosen, or the chosen one was deleted.
  String? get chosenOffer =>
      _offers?.any((offer) => offer.id == _offerId) ?? false ? _offerId : null;

  /// While the offers cannot be read, the one it had is kept.
  bool get _hasOffer =>
      _offers == null ? _offerId.isNotEmpty : chosenOffer != null;

  Future<void> loadOffers() async {
    _change(() => _offersFailed = false);
    final result = await _catalog.offers();
    _change(() {
      _offers = result.data;
      _offersFailed = result.isFailure;
      _offersError = result.errorMessage;
    });
  }

  /// Only complete https links work on every phone.
  static LinkProblem? linkProblem(String text) {
    if (text.trim().isEmpty) return LinkProblem.missing;
    final uri = Uri.tryParse(text.trim());
    return uri == null || uri.scheme != 'https' || uri.host.isEmpty
        ? LinkProblem.invalid
        : null;
  }

  // ---- When it is shown ----

  /// First and last day, both included; null means no limit.
  DateTime? get startsOn => _startsOn;
  DateTime? _startsOn;
  set startsOn(DateTime? day) => _change(() => _startsOn = day);

  DateTime? get endsOn => _endsOn;
  DateTime? _endsOn;
  set endsOn(DateTime? day) => _change(() => _endsOn = day);

  bool get isActive => _active;
  bool _active;
  set isActive(bool active) => _change(() => _active = active);

  static bool isOrder(String text) => int.tryParse(text.trim()) != null;

  // ---- Saving ----

  bool get isSaving => _saving;
  bool _saving = false;

  AnnouncementProblem? get problem => _problem;
  AnnouncementProblem? _problem;

  String? get serverError => _serverError;
  String? _serverError;

  /// True once it is stored; otherwise [problem] says why not.
  Future<bool> save({
    required String title,
    required String titleAr,
    required String body,
    required String bodyAr,
    required String link,
    required String order,
  }) async {
    final startsOn = _startsOn;
    final endsOn = _endsOn;
    final isComplete = (title + titleAr).trim().isNotEmpty &&
        isOrder(order) &&
        (hasUpload || linkProblem(_pictureLink) != LinkProblem.invalid) &&
        (_target != AnnouncementTarget.url || linkProblem(link) == null) &&
        (_target != AnnouncementTarget.offer || _hasOffer);
    _change(() {
      _problem = startsOn != null && endsOn != null && endsOn.isBefore(startsOn)
          ? AnnouncementProblem.dates
          : isComplete
              ? null
              : AnnouncementProblem.checkInput;
      _saving = _problem == null;
    });
    if (!_saving) return false;
    final result = await _announcements.save(Announcement(
      id: item.id,
      title: title.trim(),
      titleAr: titleAr.trim(),
      body: body.trim(),
      bodyAr: bodyAr.trim(),
      imageUrl: hasUpload ? _uploaded : _pictureLink.trim(),
      target: _target,
      linkUrl: _target == AnnouncementTarget.url ? link.trim() : '',
      offerId: _target == AnnouncementTarget.offer ? _offerId : '',
      startsOn: startsOn,
      endsOn: endsOn,
      isActive: _active,
      sortOrder: int.parse(order.trim()),
    ));
    _change(() {
      _saving = false;
      if (result.isFailure) {
        _problem = AnnouncementProblem.refused;
        _serverError = result.errorMessage;
      }
    });
    return result.isSuccess;
  }
}

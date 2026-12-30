import 'package:image_picker/image_picker.dart' show XFile;

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/announcement_model.dart';

/// The home screen's announcements, as the administrator manages them.
class AnnouncementsRepository {
  const AnnouncementsRepository();

  ApiService get _api => ApiService.instance;

  Future<ApiResult<List<Announcement>>> all() => _api.getAdminAnnouncements();

  /// Without an id it is added.
  Future<ApiResult<void>> save(Announcement announcement) =>
      _api.saveAdminAnnouncement(announcement);

  Future<ApiResult<void>> delete(String id) => _api.deleteAdminAnnouncement(id);

  /// Stores a picture and returns its address on the server.
  Future<ApiResult<String>> uploadPicture(XFile picture) =>
      _api.uploadAnnouncementImage(picture);

  /// The full link of a stored picture; other links stay as they are.
  String pictureUrl(String address) => ApiService.absoluteUrl(address);
}

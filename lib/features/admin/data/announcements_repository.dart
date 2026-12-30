import 'package:dio/dio.dart' show FormData;
import 'package:image_picker/image_picker.dart' show XFile;

import '../../../core/api/api_client.dart';
import '../../../core/api/photo_part.dart';
import '../../../core/services/api_result.dart';
import '../../../models/announcement_model.dart';

/// The home screen's announcements, as the administrator manages them.
class AnnouncementsRepository {
  const AnnouncementsRepository();

  static ApiClient get _api => ApiClient.instance;

  static const _path = '/admin/announcements';

  Future<ApiResult<List<Announcement>>> all() =>
      _api.list(_path, 'announcements', Announcement.fromJson);

  /// Without an id it is added.
  Future<ApiResult<void>> save(Announcement announcement) =>
      _api.save(_path, announcement.toJson(), id: announcement.id);

  Future<ApiResult<void>> delete(String id) =>
      _api.send((http) => http.delete('$_path/$id'));

  /// Stores a picture and returns its address on the server.
  Future<ApiResult<String>> uploadPicture(XFile picture) =>
      _api.request((http) async {
        final answer = await http.post(
          '/admin/announcement-images',
          data: FormData.fromMap({'image': await photoPart(picture)}),
        );
        return answer.data['image_url'] as String;
      });

  /// The full link of a stored picture; other links stay as they are.
  String pictureUrl(String address) => ApiClient.absoluteUrl(address);
}

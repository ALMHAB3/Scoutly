import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import 'api_errors.dart';

/// [photo] as a part of a form, named [name] with the ending of its type.
/// Throws a [UserFacingException] for a photo the server would refuse.
Future<MultipartFile> photoPart(XFile photo, {String name = 'profile'}) async {
  const maxBytes = 5 * 1024 * 1024;
  final extension =
      photo.name.contains('.') ? photo.name.split('.').last.toLowerCase() : '';
  var mimeType = photo.mimeType?.split(';').first.trim().toLowerCase();

  if (mimeType == null ||
      mimeType.isEmpty ||
      mimeType == 'application/octet-stream') {
    mimeType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => '',
    };
  }
  if (mimeType == 'image/jpg') mimeType = 'image/jpeg';
  if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(mimeType)) {
    throw UserFacingException(currentTexts.errorPhotoType);
  }

  final length = await photo.length();
  if (length == 0 || length > maxBytes) {
    throw UserFacingException(currentTexts.errorPhotoTooLarge);
  }
  final bytes = await photo.readAsBytes();
  if (bytes.isEmpty || bytes.length > maxBytes) {
    throw UserFacingException(currentTexts.errorPhotoTooLarge);
  }

  final ending =
      mimeType == 'image/jpeg' ? 'jpg' : mimeType.substring('image/'.length);
  return MultipartFile.fromBytes(
    bytes,
    filename: '$name.$ending',
    contentType: DioMediaType.parse(mimeType),
  );
}

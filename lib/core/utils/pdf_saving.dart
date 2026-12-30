import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

/// MainActivity.kt answers it.
const _downloads = MethodChannel('scoutly/downloads');

/// Puts a PDF on the customer's device. True when it went straight into the
/// Downloads folder of an Android phone, which shows nothing by itself.
/// Browsers show their own download, and other phones ask where to keep the
/// file or whom to send it.
Future<bool> savePdf(Uint8List bytes, String name) async {
  if (await _putInDownloads(bytes, name)) return true;
  await Printing.sharePdf(bytes: bytes, filename: name);
  return false;
}

Future<bool> _putInDownloads(Uint8List bytes, String name) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
  try {
    return await _downloads
            .invokeMethod<bool>('savePdf', {'name': name, 'bytes': bytes}) ??
        false;
  } on Exception catch (error) {
    debugPrint('The PDF could not be put in Downloads: $error');
    return false;
  }
}

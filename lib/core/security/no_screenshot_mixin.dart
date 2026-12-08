import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:no_screenshot/no_screenshot.dart';

/// Blocks screenshots and screen recording while a screen that shows
/// passport, visa or payment details is open (and hides its content in the
/// app switcher on Android).
///
/// Add `with NoScreenshotMixin` to the screen's State. Screens can stack (a
/// payment screen opened from the traveller form), so protection is counted
/// and only lifted when the last protected screen closes.
mixin NoScreenshotMixin<T extends StatefulWidget> on State<T> {
  static int _open = 0;

  @override
  void initState() {
    super.initState();
    _open++;
    if (_open == 1) _apply(off: true);
  }

  @override
  void dispose() {
    _open = _open > 0 ? _open - 1 : 0;
    if (_open == 0) _apply(off: false);
    super.dispose();
  }

  static Future<void> _apply({required bool off}) async {
    if (kIsWeb) return; // browsers can't block screenshots
    try {
      final guard = NoScreenshot.instance;
      off ? await guard.screenshotOff() : await guard.screenshotOn();
    } catch (error) {
      // Platforms without the plugin (tests, desktop) just stay as they are.
      debugPrint('Screenshot protection unavailable: $error');
    }
  }
}

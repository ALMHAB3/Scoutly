import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/constants/app_colors.dart';
import 'ui/ui.dart';

import 'package:scoutly/global_widgets/scoutly_loading_indicator.dart';
/// صورة من الشبكة مع حالة تحميل وبديل (Gradient + أيقونة) لو الرابط فاضي
/// أو فشل التحميل — عشان ما يظهر أبداً مربع أحمر/صورة مكسورة.
class AppNetworkImage extends StatelessWidget {
  final String? url;
  final IconData fallbackIcon;
  final Gradient? fallbackGradient;
  final BoxFit fit;
  final double? width;
  final double? height;

  const AppNetworkImage({
    super.key,
    required this.url,
    this.fallbackIcon = Icons.image_outlined,
    this.fallbackGradient,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
  });

  static final _wikimediaHost = RegExp(r'(^|\.)wiki[mp]edia\.org$');
  static final _wikimediaThumbnail = RegExp(
    r'^https?://(?:upload|thumb)\.wikimedia\.org/(wikipedia/[^/]+)/thumb/'
    r'(.+)/[^/]+$',
  );

  /// Wikimedia refuses requests that keep the HTTP library's default name.
  /// Browsers send their own and do not allow changing it.
  @visibleForTesting
  static Map<String, String>? headersFor(String url) =>
      !kIsWeb && _wikimediaHost.hasMatch(Uri.tryParse(url)?.host ?? '')
          ? const {'User-Agent': 'TravelGuideApp/1.0'}
          : null;

  /// The full-size photo behind a Wikimedia thumbnail, which still exists when
  /// a thumbnail of that width does not.
  @visibleForTesting
  static String? originalPhotoOf(String url) {
    final match = _wikimediaThumbnail.firstMatch(url);
    if (match == null) return null;
    return 'https://upload.wikimedia.org/${match[1]}/${match[2]}';
  }

  Widget _fallback() {
    final gradient = fallbackGradient ?? AppColors.destinationGradients.first;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(gradient: gradient),
      alignment: Alignment.center,
      child: Icon(fallbackIcon,
          color: AppColors.white.withValues(alpha: 0.55), size: 36),
    );
  }

  @override
  Widget build(BuildContext context) {
    final src = url?.trim();
    if (src == null || src.isEmpty || !src.startsWith('http')) {
      return _fallback();
    }
    return _photo(src, retryOriginal: true);
  }

  Widget _photo(String src, {required bool retryOriginal}) {
    return Image.network(
      src,
      headers: headersFor(src),
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          width: width,
          height: height,
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.darkSurface
              : context.uiTint,
          alignment: Alignment.center,
          child: const SizedBox(
            width: 22,
            height: 22,
            child: ScoutlyLoadingIndicator(),
          ),
        );
      },
      errorBuilder: (_, __, ___) {
        final original = retryOriginal ? originalPhotoOf(src) : null;
        return original == null
            ? _fallback()
            : _photo(original, retryOriginal: false);
      },
    );
  }
}

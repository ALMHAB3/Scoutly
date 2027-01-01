import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import 'locale_controller.dart';

/// Changes the language of the app with one tap. It is named in the language
/// it changes to, so whoever cannot read the page still finds it.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key}) : _isShort = false;

  /// A circle with the short name of the language, on a dark background.
  const LanguageButton.short({super.key}) : _isShort = true;

  final bool _isShort;

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final name = isArabic ? 'English' : 'العربية';
    final shape = _isShort ? const CircleBorder() : const StadiumBorder();
    void change() =>
        LocaleController.instance.setLocale(Locale(isArabic ? 'en' : 'ar'));
    return Semantics(
      // A button of its own, not a part of the page that can be tapped too.
      container: true,
      button: true,
      label: name,
      onTap: change,
      excludeSemantics: true,
      child: Material(
        color: AppColors.white.withValues(alpha: _isShort ? 0.2 : 0.9),
        shape: shape,
        child: InkWell(
          customBorder: shape,
          onTap: change,
          child: _isShort
              ? SizedBox.square(
                  dimension: 48,
                  child: Center(
                    child: Text(
                      isArabic ? 'EN' : 'ع',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                )
              : Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.language_rounded,
                          size: 20, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(
                        name,
                        style: const TextStyle(
                          color: AppColors.authText,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import 'ui/ui.dart';

/// شاشة خطأ بديلة للـ Spinner اللانهائي اللي كان بيظهر لو وصلت الشاشة
/// من غير الموديل/الكنترولر المطلوب (مثلاً navigation من غير الـ arguments
/// الصحيحة). بدل ما المستخدم يفضل شايف تحميل من غير أي تفسير، بيشوف رسالة
/// واضحة وزرار رجوع.
class BookingLoadError extends StatelessWidget {
  const BookingLoadError({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      body: AppEmptyState(
        icon: Icons.error_outline_rounded,
        title: l10n.bookingLoadError,
        body: l10n.bookingLoadErrorSubtitle,
        isError: true,
        actions: [
          AppButton.icon(
            expand: false,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_rounded),
            label: Text(l10n.goBack),
          ),
        ],
      ),
    );
  }
}

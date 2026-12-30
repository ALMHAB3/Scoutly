import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';

/// How the fields of a listing look, by its type.
InputDecoration listingInputDecoration(
  BuildContext context,
  String type, {
  String? labelText,
  String? helperText,
  String? hintText,
  Widget? suffixIcon,
}) {
  if (const {'transfer', 'package'}.contains(type)) {
    return InputDecoration(
      filled: false,
      labelText: labelText,
      helperText: helperText,
      hintText: hintText,
      helperMaxLines: 2,
      errorMaxLines: 2,
      suffixIcon: suffixIcon,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 16,
      ),
      border: const OutlineInputBorder(),
    );
  }
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final borderColor = isDark ? AppColors.darkBorder : context.uiBorder;
  return InputDecoration(
    filled: true,
    fillColor: isDark ? AppColors.darkSurfaceSecondary : context.uiField,
    labelText: labelText,
    helperText: helperText,
    hintText: hintText,
    helperMaxLines: 2,
    errorMaxLines: 2,
    suffixIcon: suffixIcon,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: 14,
      vertical: 16,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: borderColor),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: borderColor),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

/// Puts a field in its place; a flight's fields have their label above.
class ListingFieldFrame extends StatelessWidget {
  const ListingFieldFrame({
    super.key,
    required this.type,
    required this.label,
    required this.child,
  });

  final String type;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => type == 'flight'
      ? Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(
                    start: 14, end: 14, bottom: 4),
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              child,
            ],
          ),
        )
      : Padding(padding: const EdgeInsets.only(bottom: 10), child: child);
}

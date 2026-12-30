import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../view_models/email_code_view_model.dart';
import '../../../../core/utils/auth_fonts.dart'
    as GoogleFonts; // ignore: library_prefixes

/// The 6-digit code from an email, drawn as one box per digit.
///
/// A single text field lies over the boxes, so pasting, the keyboard's
/// one-time-code suggestion and screen readers work as in any other field.
class EmailCodeField extends StatefulWidget {
  static const length = EmailCodeViewModel.codeLength;

  final TextEditingController controller;
  final String label;
  final String? errorText;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  /// Called when the last digit is entered.
  final VoidCallback? onCompleted;

  const EmailCodeField({
    super.key,
    required this.controller,
    required this.label,
    this.errorText,
    this.enabled = true,
    this.onChanged,
    this.onCompleted,
  });

  @override
  State<EmailCodeField> createState() => _EmailCodeFieldState();
}

class _EmailCodeFieldState extends State<EmailCodeField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Digits read left to right in Arabic too.
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: 56,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ExcludeSemantics(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([widget.controller, _focus]),
                    builder: (_, __) => Row(
                      children: [
                        for (var i = 0; i < EmailCodeField.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          Expanded(child: _box(i, error != null)),
                        ],
                      ],
                    ),
                  ),
                ),
                Semantics(
                  label: widget.label,
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    enabled: widget.enabled,
                    expands: true,
                    maxLines: null,
                    showCursor: false,
                    enableInteractiveSelection: true,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      const LatinDigitsFormatter(),
                      LengthLimitingTextInputFormatter(EmailCodeField.length),
                    ],
                    style: const TextStyle(color: AppColors.transparent),
                    decoration: const InputDecoration(
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                    ),
                    onChanged: (value) {
                      widget.onChanged?.call(value);
                      if (value.length == EmailCodeField.length) {
                        widget.onCompleted?.call();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                    fontSize: 12, color: AppColors.authError),
              ),
            ),
          ),
      ],
    );
  }

  Widget _box(int index, bool hasError) {
    final code = widget.controller.text;
    final filled = index < code.length;
    final current = _focus.hasFocus &&
        index == code.length.clamp(0, EmailCodeField.length - 1);
    final border = hasError
        ? AppColors.authError
        : current
            ? AppColors.authNavy
            : filled
                ? AppColors.authNavy.withValues(alpha: 0.35)
                : AppColors.transparent;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled
            ? AppColors.authNavy.withValues(alpha: 0.06)
            : AppColors.authFieldBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1.4),
      ),
      child: Text(
        filled ? code[index] : '',
        style: GoogleFonts.poppins(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: AppColors.authText,
        ),
      ),
    );
  }
}

/// Keeps digits only, writing Arabic and Persian ones (٠-٩ ۰-۹) as 0-9.
class LatinDigitsFormatter extends TextInputFormatter {
  const LatinDigitsFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = StringBuffer();
    for (final unit in newValue.text.runes) {
      final digit = switch (unit) {
        >= 0x30 && <= 0x39 => unit - 0x30,
        >= 0x0660 && <= 0x0669 => unit - 0x0660,
        >= 0x06F0 && <= 0x06F9 => unit - 0x06F0,
        _ => null,
      };
      if (digit != null) digits.write(digit);
    }
    final text = digits.toString();
    return text == newValue.text
        ? newValue
        : TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
  }
}

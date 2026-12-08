import 'package:flutter/material.dart';

/// Section a payment method is listed under on "How would you like to pay?".
enum PaymentMethodGroup { cards, wallets, other }

/// A payment method the connected payment gateway really offers (the server
/// lists them from its configuration; nothing here is invented client-side).
class PaymentMethodOption {
  final String id;
  final PaymentMethodGroup group;

  /// Real payments only: "otp" (wallet, code by SMS) or "redirect" (hosted
  /// card page). Null while the server runs the payment simulator.
  final String? flow;

  /// Digits of the SMS code for an "otp" method.
  final int? otpLength;

  /// False while the method's payment gateway isn't connected on the
  /// server yet: the tile is shown but can't be chosen.
  final bool available;

  const PaymentMethodOption({
    required this.id,
    required this.group,
    this.flow,
    this.otpLength,
    this.available = true,
  });

  static PaymentMethodOption? fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim().toLowerCase();
    if (!_names.containsKey(id)) return null;
    final group = switch ((json['group'] ?? '').toString()) {
      'wallets' => PaymentMethodGroup.wallets,
      'other' => PaymentMethodGroup.other,
      _ => PaymentMethodGroup.cards,
    };
    final flow = json['flow'];
    final otpLength = json['otp_length'];
    return PaymentMethodOption(
      id: id,
      group: group,
      flow: flow == 'otp' || flow == 'redirect' ? flow as String : null,
      otpLength:
          otpLength is num ? otpLength.toInt() : int.tryParse('$otpLength'),
      available: json['available'] != false,
    );
  }

  /// Paid with a code sent by SMS to the customer's phone.
  bool get usesOtp => flow == 'otp';

  /// Sadad also asks for the account holder's birth year.
  bool get needsBirthYear => id == 'sadad';

  /// Yusr Pay and Masrafi Pay (through DPAY) take the bank card number
  /// instead of a mobile number; the bank sends the code by SMS.
  bool get needsCardNumber => id == 'yusr_pay' || id == 'masrafi_pay';

  IconData get icon => switch (id) {
        'card' => Icons.credit_card_rounded,
        'tadawul' => Icons.account_balance_rounded,
        'sadad' => Icons.phone_iphone_rounded,
        'edfaali' => Icons.phone_android_rounded,
        'yusr_pay' => Icons.account_balance_wallet_rounded,
        'masrafi_pay' => Icons.account_balance_rounded,
        _ => Icons.payments_rounded,
      };

  String name(bool arabic) => _names[id]!.$1.pick(arabic);
  String detail(bool arabic) => _names[id]!.$2.pick(arabic);

  static const _names = <String, ((String, String), (String, String))>{
    'card': (
      ('Bank card', 'بطاقة مصرفية'),
      ('Visa, Mastercard', 'فيزا، ماستركارد')
    ),
    'tadawul': (
      ('Libyan bank card', 'بطاقة مصرفية محلية'),
      ('Tadawul and local bank cards', 'تداول والبطاقات المحلية')
    ),
    'sadad': (('Sadad', 'سداد'), ('Libyana mobile wallet', 'محفظة ليبيانا')),
    'edfaali': (
      ('Edfaali', 'ادفع لي'),
      ('Almadar mobile wallet', 'محفظة المدار')
    ),
    'yusr_pay': (
      ('Yusr Pay', 'يسر باي'),
      ('National Commercial Bank', 'المصرف التجاري الوطني')
    ),
    'masrafi_pay': (
      ('Masrafi Pay', 'مصرفي باي'),
      ('Jumhouria Bank', 'مصرف الجمهورية')
    ),
  };
}

extension on (String, String) {
  String pick(bool arabic) => arabic ? $2 : $1;
}

import 'package:flutter/material.dart';

/// Section a payment method is listed under on "How would you like to pay?".
enum PaymentMethodGroup { cards, wallets, other }

/// A payment method the connected payment gateway really offers (the server
/// lists them from its configuration; nothing here is invented client-side).
class PaymentMethodOption {
  final String id;
  final PaymentMethodGroup group;

  /// Real payments only: "redirect" (MyPay's hosted payment page). Null
  /// while the server runs the payment simulator.
  final String? flow;

  /// False while the method's payment gateway isn't connected on the
  /// server yet: the tile is shown but can't be chosen.
  final bool available;

  const PaymentMethodOption({
    required this.id,
    required this.group,
    this.flow,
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
    return PaymentMethodOption(
      id: id,
      group: group,
      flow: flow == 'redirect' ? 'redirect' : null,
      available: json['available'] != false,
    );
  }

  IconData get icon => switch (id) {
        'card' => Icons.credit_card_rounded,
        'tadawul' => Icons.account_balance_rounded,
        'sadad' => Icons.phone_iphone_rounded,
        'edfaali' => Icons.phone_android_rounded,
        'yusr_pay' => Icons.account_balance_wallet_rounded,
        'masrafi_pay' => Icons.account_balance_rounded,
        'sahary_pay' => Icons.account_balance_wallet_rounded,
        'mobicash' => Icons.phone_iphone_rounded,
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
    'sahary_pay': (
      ('Sahara Pay', 'صحاري باي'),
      ('Sahara Bank', 'مصرف الصحاري')
    ),
    'mobicash': (
      ('MobiCash', 'موبي كاش'),
      ('Mobile wallet', 'محفظة إلكترونية')
    ),
  };
}

extension on (String, String) {
  String pick(bool arabic) => arabic ? $2 : $1;
}

import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../models/payment_method_option.dart';

/// The logo of a payment service. The tile is white in the dark theme too,
/// since some of the logos are dark themselves.
class PaymentMethodLogo extends StatelessWidget {
  const PaymentMethodLogo(this.method, {super.key, this.size = 56});

  final PaymentMethodOption method;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.08),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(size * 0.26),
          border: Border.all(color: context.uiBorder),
        ),
        // The name is always written next to it.
        child: Image.asset(
          method.logo,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
        ),
      );
}

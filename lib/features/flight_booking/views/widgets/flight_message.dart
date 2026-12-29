import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';

/// Says why there are no flights, with one or two ways on.
class FlightMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String buttonLabel;
  final VoidCallback onPressed;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryPressed;

  const FlightMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.buttonLabel,
    required this.onPressed,
    this.secondaryLabel,
    this.onSecondaryPressed,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: AppEmptyState(
              icon: icon,
              title: title,
              actions: [
                AppButton.label(
                    text: buttonLabel, expand: false, onPressed: onPressed),
                if (secondaryLabel != null)
                  AppButton.label(
                    text: secondaryLabel!,
                    expand: false,
                    variant: AppButtonVariant.secondary,
                    onPressed: onSecondaryPressed,
                  ),
              ],
            ),
          ),
        ),
      );
}

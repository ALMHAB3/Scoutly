import 'package:flutter/material.dart';

import '../../../../global_widgets/ui/ui.dart';

/// A card of the partner dashboard.
class PartnerPanel extends StatelessWidget {
  final Widget child;
  const PartnerPanel({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      shadow: false,
      child: child,
    );
  }
}

class PartnerHeading extends StatelessWidget {
  final String label;
  const PartnerHeading(this.label, {super.key});

  @override
  Widget build(BuildContext context) => Text(label,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800));
}

/// Says that a section has nothing to show.
class PartnerEmptyPanel extends StatelessWidget {
  final String label;
  const PartnerEmptyPanel(this.label, {super.key});

  @override
  Widget build(BuildContext context) => PartnerPanel(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
        ),
      );
}

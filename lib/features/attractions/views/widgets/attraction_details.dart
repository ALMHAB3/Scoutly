import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/attraction_model.dart';

/// Photographer, license and links that the photo's license asks for.
class PhotoCredit extends StatelessWidget {
  const PhotoCredit(this.attraction, {super.key});

  final AttractionModel attraction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.photoCredit(attraction.imageCredit!),
          style: TextStyle(color: context.uiMuted, fontSize: 12),
        ),
        Wrap(children: [
          for (final (label, address) in [
            (l10n.photoSourcePage, attraction.imageSourceUrl),
            (l10n.photoLicense, attraction.imageLicenseUrl),
          ])
            if (address != null && address.startsWith('https://'))
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(address),
                  mode: LaunchMode.externalApplication,
                ).catchError((_) => false),
                child: Text(label),
              ),
        ]),
      ],
    );
  }
}

/// A small coloured label, such as the category.
class AttractionTag extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  const AttractionTag(this.label, this.icon, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.2))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: context.uiAccent(color), size: 13),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(
                color: context.uiAccent(color),
                fontWeight: FontWeight.w600,
                fontSize: 12))
      ]),
    );
  }
}

/// A titled card of [AttractionInfoRow]s.
class AttractionInfoCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const AttractionInfoCard(
      {super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 10),
      AppCard(
        padding: const EdgeInsets.all(14),
        radius: 14,
        shadow: false,
        child: Column(children: children),
      ),
    ]);
  }
}

class AttractionInfoRow extends StatelessWidget {
  final String label, value;
  const AttractionInfoRow(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child:
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: TextStyle(color: context.uiMuted, fontSize: 13)),
          Text(value,
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ]),
      );
}

/// Icon button with a dark translucent circle so it stays visible on top of
/// any photo, and on the solid app bar once the header collapses.
class OverlayIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  const OverlayIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: Colors.black.withValues(alpha: 0.45),
        shape: const CircleBorder(
          side: BorderSide(color: Colors.white54),
        ),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, color: AppColors.white, size: 22),
          onPressed: onPressed,
        ),
      ),
    );
  }
}

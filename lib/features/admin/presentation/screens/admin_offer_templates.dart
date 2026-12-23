import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../global_widgets/ui/ui.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../models/travel_package_model.dart';

/// Suggested programs for Libyan cities. The hotel price is a round starting
/// figure, not a quote: the admin reviews it, and picks the flight, in the
/// offer editor before anything is published.
Future<List<TravelPackage>> loadOfferTemplates() async {
  final raw = await rootBundle.loadString('assets/data/offer_templates.json');
  return (jsonDecode(raw) as List)
      .map((item) => TravelPackage.fromJson(item as Map<String, dynamic>))
      .toList();
}

/// Lets the admin pick a program; null when nothing was picked.
Future<TravelPackage?> showOfferTemplates(
  BuildContext context, {
  Set<String> existingTitles = const {},
}) async {
  final templates = await loadOfferTemplates();
  if (!context.mounted) return null;
  return showModalBottomSheet<TravelPackage>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      final language = Localizations.localeOf(context).languageCode;
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .8,
          child: ListView.builder(
            itemCount: templates.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Text(
                    l10n.adminOfferTemplatesHint,
                    style: TextStyle(color: context.uiMuted, fontSize: 13),
                  ),
                );
              }
              final template = templates[index - 1];
              return ListTile(
                leading: Icon(template.icon, color: context.uiPrimary),
                title: Text(template.displayTitle(language)),
                subtitle: Text(
                  '${template.displayLocation(language)} · '
                  '${l10n.hotelNightsSummary(template.durationNights)}',
                ),
                trailing: existingTitles.contains(template.title)
                    ? Text(l10n.adminOfferTemplateAdded,
                        style:
                            TextStyle(color: context.uiSuccess, fontSize: 12))
                    : null,
                onTap: () => Navigator.pop(context, template),
              );
            },
          ),
        ),
      );
    },
  );
}

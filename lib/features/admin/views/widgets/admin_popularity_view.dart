import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../models/admin_dashboard_model.dart';
import 'admin_panel.dart';

/// How often places and countries were opened.
class AdminPopularityView extends StatelessWidget {
  const AdminPopularityView({super.key, required this.popularity});

  final AdminAttractionPopularity popularity;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminPanel(
          title: l10n.adminCountryVisits,
          child: popularity.countries.isEmpty
              ? AdminEmptyText(l10n.adminNoCountryVisits)
              : Column(
                  children: popularity.countries
                      .map((item) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.public_rounded),
                            title: Text(
                              item.country == 'Unspecified country'
                                  ? l10n.adminUnspecifiedCountry
                                  : item.country,
                            ),
                            trailing: Text(
                              NumberFormat.decimalPattern(
                                      Localizations.localeOf(context)
                                          .toString())
                                  .format(item.visitCount),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ))
                      .toList(),
                ),
        ),
        const SizedBox(height: 18),
        AdminPanel(
          title: l10n.adminPlaceVisits,
          child: popularity.places.isEmpty
              ? AdminEmptyText(l10n.adminNoPlaceVisits)
              : Column(
                  children: popularity.places
                      .map((item) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.place_outlined),
                            title: Text(item.title),
                            subtitle: Text([
                              item.city,
                              item.country.isEmpty
                                  ? l10n.adminUnspecifiedCountry
                                  : item.country,
                            ].where((part) => part.isNotEmpty).join(', ')),
                            trailing: Text(
                              NumberFormat.decimalPattern(
                                      Localizations.localeOf(context)
                                          .toString())
                                  .format(item.visitCount),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ))
                      .toList(),
                ),
        ),
      ],
    );
  }
}

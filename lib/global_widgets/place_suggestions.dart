import 'package:flutter/material.dart';

import '../core/utils/highlight_match.dart';
import 'ui/ui.dart';

/// The list under a search field, with the places the typed text could mean.
class PlaceSuggestions extends StatelessWidget {
  const PlaceSuggestions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Material(
          elevation: 5,
          color: context.uiSurface,
          borderRadius: BorderRadius.circular(14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: ListView(
              padding: EdgeInsets.zero,
              primary: false,
              shrinkWrap: true,
              children: children,
            ),
          ),
        ),
      );
}

/// A place of [PlaceSuggestions], with the [typed] part of its name marked.
class PlaceSuggestionTile extends StatelessWidget {
  const PlaceSuggestionTile({
    super.key,
    required this.name,
    required this.country,
    required this.typed,
    required this.onTap,
  });

  final String name;
  final String country;
  final String typed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        leading: const Icon(Icons.place_outlined),
        title: Text.rich(highlightMatch(name, typed, context.uiPrimary)),
        subtitle: country.isEmpty ? null : Text(country),
        onTap: onTap,
      );
}

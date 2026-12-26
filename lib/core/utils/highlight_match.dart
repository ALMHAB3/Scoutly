import 'package:flutter/material.dart';

/// [value] with the first part that matches [query] shown in [color].
TextSpan highlightMatch(String value, String query, Color color) {
  final normalizedQuery = query.trim();
  final start = value.toLowerCase().indexOf(normalizedQuery.toLowerCase());
  if (normalizedQuery.isEmpty || start < 0) return TextSpan(text: value);
  final end = start + normalizedQuery.length;
  return TextSpan(children: [
    TextSpan(text: value.substring(0, start)),
    TextSpan(
      text: value.substring(start, end),
      style: TextStyle(color: color, fontWeight: FontWeight.w800),
    ),
    TextSpan(text: value.substring(end)),
  ]);
}

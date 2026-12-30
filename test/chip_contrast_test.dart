import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/constants/app_theme.dart';

void main() {
  testWidgets('the words on a chip are readable', (tester) async {
    final data = AppTheme.lightTheme(isArabic: true);
    await tester.pumpWidget(MaterialApp(
      theme: data,
      home: Scaffold(
        body: InputChip(label: const Text('المدينة'), onDeleted: () {}),
      ),
    ));
    final text = tester
        .renderObject<RenderParagraph>(find.text('المدينة'))
        .text
        .style!
        .color!;
    final lights = [text, data.chipTheme.backgroundColor!]
        .map((color) => color.computeLuminance() + 0.05);
    expect(lights.reduce(max) / lights.reduce(min), greaterThan(4.5));
  });
}

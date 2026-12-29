import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('UI fonts load from bundled assets without network fetching', () async {
    final allowRuntimeFetching = GoogleFonts.config.allowRuntimeFetching;
    GoogleFonts.config.allowRuntimeFetching = false;
    addTearDown(() {
      GoogleFonts.config.allowRuntimeFetching = allowRuntimeFetching;
    });

    for (final weight in FontWeight.values) {
      GoogleFonts.cairo(fontWeight: weight);
      GoogleFonts.plusJakartaSans(fontWeight: weight);
      GoogleFonts.poppins(fontWeight: weight);
    }

    await GoogleFonts.pendingFonts();
  });
}

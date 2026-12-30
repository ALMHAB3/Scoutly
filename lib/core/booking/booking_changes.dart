import 'package:flutter/foundation.dart';

/// Tells when something was booked or cancelled anywhere in the app.
class BookingChanges extends ChangeNotifier {
  BookingChanges._();
  static final BookingChanges instance = BookingChanges._();

  void report() => notifyListeners();
}

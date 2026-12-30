import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// The icon of a service: flight, hotel, car or visa.
IconData packageIcon(String type) => switch (type) {
      'flight' => Icons.flight_takeoff_rounded,
      'hotel' => Icons.hotel_rounded,
      'car' => Icons.directions_car_rounded,
      _ => Icons.assignment_ind_rounded,
    };

/// The name of a service in the app's language.
String packageLabel(AppLocalizations l10n, String type) => switch (type) {
      'flight' => l10n.packageItemFlight,
      'hotel' => l10n.packageItemHotel,
      'car' => l10n.packageItemCar,
      _ => l10n.packageItemVisa,
    };

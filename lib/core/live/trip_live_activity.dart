import 'package:flutter/foundation.dart';
import 'package:live_activities/live_activities.dart';

import '../../models/trip_model.dart';
import '../services/api_service.dart';
import '../../global_widgets/locale_controller.dart';

/// Shows the traveller's next flight on the iPhone Lock Screen and in the
/// Dynamic Island (iOS 16.1+), from a few hours before departure until it
/// lands.
///
/// The countdown and the "boarding" switch run on the device clock inside
/// the widget, so the app does not need to be open. The app refreshes the
/// activity whenever it starts (and the trips list loads), and ends it once
/// the flight has landed or the trip is cancelled.
///
/// The look itself is native SwiftUI in ios/ScoutlyTripWidget; see
/// docs/ios-live-activity.md for the one-time Xcode setup.
class TripLiveActivity {
  TripLiveActivity._();

  /// Shared with the widget extension (App Group capability on both).
  static const String appGroupId = 'group.com.scoutly.app';

  /// Show the card from this long before departure. iOS ends a Live
  /// Activity on its own after 8 hours, so this plus a domestic flight has
  /// to fit inside that.
  static const Duration showFrom = Duration(hours: 6);

  /// Without an arrival time, keep it this long after departure.
  static const Duration assumedFlight = Duration(hours: 3);

  static final LiveActivities _plugin = LiveActivities();
  static bool? _ready;

  static bool get _supportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<bool> _init() async {
    if (_ready != null) return _ready!;
    if (!_supportedPlatform) return _ready = false;
    try {
      await _plugin.init(appGroupId: appGroupId);
      return _ready = await _plugin.areActivitiesEnabled();
    } catch (error) {
      debugPrint('Live Activities unavailable: $error');
      return _ready = false;
    }
  }

  /// Loads the user's flights and brings the Live Activity up to date.
  static Future<void> refreshFromServer() async {
    if (!_supportedPlatform) return;
    final result = await ApiService.instance.getMyFlightTrips();
    if (result.isSuccess && result.data != null) await sync(result.data!);
  }

  /// Shows the next flight in [trips] that is due, and ends any others.
  static Future<void> sync(List<TripModel> trips, {DateTime? now}) async {
    if (!await _init()) return;
    final trip = pickTrip(trips, now ?? DateTime.now());
    try {
      final keep = trip == null ? null : activityId(trip);
      for (final id in await _plugin.getAllActivitiesIds()) {
        if (id != keep) await _plugin.endActivity(id);
      }
      if (trip != null) {
        await _plugin.createOrUpdateActivity(
          activityId(trip),
          payload(trip),
          removeWhenAppIsKilled: false,
          staleIn: _landing(trip).difference(DateTime.now()),
        );
      }
    } catch (error) {
      debugPrint('Live Activity update failed: $error');
    }
  }

  /// The upcoming flight to show now, if any: the soonest one that departs
  /// within [showFrom] and has not landed yet.
  @visibleForTesting
  static TripModel? pickTrip(List<TripModel> trips, DateTime now) {
    final due = trips.where((t) {
      if (t.status == 'cancelled') return false;
      final opensAt = t.departureDate.subtract(showFrom);
      return !now.isBefore(opensAt) && now.isBefore(_landing(t));
    }).toList()
      ..sort((a, b) => a.departureDate.compareTo(b.departureDate));
    return due.isEmpty ? null : due.first;
  }

  static DateTime _landing(TripModel t) =>
      t.arrivalDate ?? t.departureDate.add(assumedFlight);

  @visibleForTesting
  static String activityId(TripModel t) => 'scoutly-trip-${t.id}';

  /// Values the SwiftUI view reads (keys must match ScoutlyTripLiveActivity).
  /// Times are seconds since 1970 so the widget can count down by itself.
  @visibleForTesting
  static Map<String, dynamic> payload(TripModel t) => {
        'flightNumber': t.flightNumber,
        'airline': t.airline ?? '',
        'originCode': t.originCode,
        'originCity': t.originCity,
        'destinationCode': t.destinationCode,
        'destinationCity': t.destinationCity,
        'departureAt': t.departureDate.millisecondsSinceEpoch ~/ 1000,
        'arrivalAt': _landing(t).millisecondsSinceEpoch ~/ 1000,
        // Boarding usually opens about 40 minutes before departure; the
        // widget switches from the countdown to "Boarding" at boardingAt.
        'boardingAt': t.departureDate
                .subtract(const Duration(minutes: 40))
                .millisecondsSinceEpoch ~/
            1000,
        'seats': t.selectedSeats.join(', '),
        'seatClass': t.seatClass ?? '',
        'bookingRef': t.bookingRef ?? '',
        'lang': LocaleController.instance.locale.languageCode,
      };
}

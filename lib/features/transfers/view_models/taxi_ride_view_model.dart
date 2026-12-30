import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../models/transfer_model.dart';

/// Where a booked taxi ride stands, worked out from its pickup time only
/// (there is no live driver location).
enum TaxiRidePhase { scheduled, soon, onRide, finished }

enum TaxiUnit { days, hours, minutes }

/// A booked ride as time goes by; it looks at the clock every 30 seconds.
class TaxiRideViewModel extends ViewModel {
  TaxiRideViewModel(this.ride, {DateTime Function() clock = DateTime.now})
      : _clock = clock {
    _timer =
        Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners());
  }

  /// "Soon" starts one hour before pickup.
  static const _soon = Duration(hours: 1);
  static const _leastProgress = 0.04;

  final TransferModel ride;
  final DateTime Function() _clock;
  late final Timer _timer;

  DateTime get pickupAt => ride.pickupTimeOrNow;

  /// The booked length of the ride, or an hour when it is not known.
  Duration get _length =>
      Duration(minutes: ride.durationMinutes > 0 ? ride.durationMinutes : 60);

  DateTime get dropoffAt => pickupAt.add(_length);

  TaxiRidePhase get phase {
    final now = _clock();
    if (now.isBefore(pickupAt.subtract(_soon))) return TaxiRidePhase.scheduled;
    if (now.isBefore(pickupAt)) return TaxiRidePhase.soon;
    if (now.isBefore(dropoffAt)) return TaxiRidePhase.onRide;
    return TaxiRidePhase.finished;
  }

  /// The time until pickup. Null once it has come.
  ({int left, TaxiUnit unit})? get countdown {
    if (phase == TaxiRidePhase.onRide || phase == TaxiRidePhase.finished) {
      return null;
    }
    final left = pickupAt.difference(_clock());
    if (left.inDays >= 1) return (left: left.inDays, unit: TaxiUnit.days);
    if (left.inHours >= 1) return (left: left.inHours, unit: TaxiUnit.hours);
    return (left: left.inMinutes.clamp(1, 59), unit: TaxiUnit.minutes);
  }

  /// From 0 to 1: fills during the last hour before pickup, then during the
  /// ride.
  double get progress {
    final now = _clock();
    final part = switch (phase) {
      TaxiRidePhase.scheduled => _leastProgress,
      TaxiRidePhase.soon =>
        1 - pickupAt.difference(now).inSeconds / _soon.inSeconds,
      TaxiRidePhase.onRide =>
        now.difference(pickupAt).inSeconds / _length.inSeconds,
      TaxiRidePhase.finished => 1.0,
    };
    return part.clamp(_leastProgress, 1.0);
  }

  bool get isPickedUp =>
      phase == TaxiRidePhase.onRide || phase == TaxiRidePhase.finished;

  /// The number of the driver, until the ride is over.
  String? get phone {
    final number = ride.driverPhone?.trim() ?? '';
    return number.isEmpty || phase == TaxiRidePhase.finished ? null : number;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}

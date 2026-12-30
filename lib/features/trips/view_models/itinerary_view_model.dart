import '../../../core/mvvm/list_view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/booking_model.dart';
import '../data/trips_repository.dart';

/// A flight, or a booking of [type], on the day it starts.
typedef ItineraryEntry = ({
  DateTime date,
  BookingType? type,
  String title,
  String subtitle,
});

/// All coming flights and bookings on one time line.
class ItineraryViewModel extends ListViewModel<ItineraryEntry> {
  ItineraryViewModel({TripsRepository trips = const TripsRepository()})
      : super(() => _read(trips));

  /// The entry is the first of its day.
  bool startsDay(int index) {
    if (index == 0) return true;
    final day = items![index].date;
    final before = items![index - 1].date;
    return day.year != before.year ||
        day.month != before.month ||
        day.day != before.day;
  }

  static Future<ApiResult<List<ItineraryEntry>>> _read(
      TripsRepository trips) async {
    final flights = await trips.flights();
    final bookings = await trips.bookings();
    // Half a time line would look like a complete one.
    final problem = flights.errorMessage ?? bookings.errorMessage;
    if (problem != null) return ApiResult.failure(problem);
    return ApiResult.success([
      for (final flight in flights.data ?? const [])
        if (flight.status == 'upcoming')
          (
            date: flight.departureDate,
            type: null,
            title: '${flight.originCode} → ${flight.destinationCode}',
            subtitle: flight.flightNumber,
          ),
      for (final booking in bookings.data ?? const [])
        if (booking.status == 'upcoming')
          (
            date: booking.date,
            type: booking.type,
            title: booking.title,
            subtitle: booking.subtitle,
          ),
    ]..sort((a, b) => a.date.compareTo(b.date)));
  }
}

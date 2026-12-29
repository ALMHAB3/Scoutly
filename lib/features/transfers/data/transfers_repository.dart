import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/transfer_model.dart';

/// Taxi rides of partners, and where the customer is.
class TransfersRepository {
  const TransfersRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

  static ApiService get _api => ApiService.instance;

  /// Throws a [CurrentLocationException] when the phone does not tell.
  Future<Position> position() => _location.getPosition();

  /// The street of a point on the map. Null when it is not known.
  Future<String?> addressOf(double latitude, double longitude) async {
    try {
      final places =
          await Geocoding().placemarkFromCoordinates(latitude, longitude);
      final place = places.isEmpty ? null : places.first;
      final address = [place?.name, place?.street, place?.locality]
          .whereType<String>()
          .map((part) => part.trim())
          .where((part) => part.isNotEmpty)
          .toSet()
          .join(', ');
      return address.isEmpty ? null : address;
    } catch (_) {
      return null;
    }
  }

  /// Rides from the city [from], cheapest first.
  Future<List<TransferModel>> rides({
    required String from,
    required String to,
    required DateTime date,
    required int passengers,
  }) =>
      _api.searchTransfers(
          from: from, to: to, date: date, passengers: passengers);

  /// Whether the customer has no other ride at that time.
  Future<ApiResult<bool>> isFree(TransferModel ride) =>
      _api.checkTransferAvailability(
        pickupTime: ride.pickupTimeOrNow,
        durationMinutes: ride.durationMinutes,
      );

  /// [paymentAttemptId] names the payment that covers the ride.
  Future<ApiResult<TransferModel>> book(
    TransferModel ride, {
    required int passengers,
    required String reference,
    int? paymentAttemptId,
  }) =>
      _api.createTransferBooking(
        ride,
        passengers: passengers,
        referenceId: reference,
        paymentAttemptId: paymentAttemptId,
      );
}

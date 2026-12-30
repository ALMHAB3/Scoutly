import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/api/api_client.dart';
import '../../../core/booking/booking_changes.dart';
import '../../../core/booking/paid_request.dart';
import '../../../core/data/partner_inventory_repository.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/transfer_model.dart';

/// Taxi rides of partners, and where the customer is.
class TransfersRepository {
  const TransfersRepository(
      {CurrentLocationService location = const CurrentLocationService()})
      : _location = location;

  final CurrentLocationService _location;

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

  /// Rides from the city [from] on [date], cheapest first. Partners offer
  /// rides by city, so [to] does not narrow them down.
  Future<List<TransferModel>> rides({
    required String from,
    required String to,
    required DateTime date,
    required int passengers,
  }) async {
    bool fits(TransferModel ride) {
      final time = ride.pickupTime;
      return _samePlace(ride.city ?? ride.pickupLocation, from) &&
          (ride.maxPassengers ?? passengers) >= passengers &&
          (time == null ||
              time.year == date.year &&
                  time.month == date.month &&
                  time.day == date.day);
    }

    final rows =
        await const PartnerInventoryRepository().tryOf('transfer', city: from);
    return rows.map(TransferModel.fromJson).where(fits).toList()
      ..sort((a, b) => a.priceUSD.compareTo(b.priceUSD));
  }

  /// Whether both name the same city. One may be longer than the other, as
  /// the server matches them too.
  static bool _samePlace(String one, String other) {
    final a = one.trim().toLowerCase(), b = other.trim().toLowerCase();
    return a.isNotEmpty && b.isNotEmpty && (a.contains(b) || b.contains(a));
  }

  /// Whether the customer has no other ride at that time.
  Future<ApiResult<bool>> isFree(TransferModel ride) =>
      ApiClient.instance.request((http) async {
        final answer =
            await http.get('/transfers/availability', queryParameters: {
          'pickup_time': ride.pickupTimeOrNow.toUtc().toIso8601String(),
          'duration_minutes': ride.durationMinutes,
        });
        return answer.data['available'] == true;
      });

  /// [paymentAttemptId] names the payment that covers the ride.
  Future<ApiResult<TransferModel>> book(
    TransferModel ride, {
    required int passengers,
    required String reference,
    int? paymentAttemptId,
  }) async {
    final result = await paidRequest(paymentAttemptId, (http) async {
      final answer = await http.post('/transfers', data: {
        'provider_name': ride.providerName,
        'vehicle_type': ride.vehicleType,
        'pickup_location': ride.pickupLocation,
        'dropoff_location': ride.dropoffLocation,
        'pickup_time': ride.pickupTime?.toUtc().toIso8601String(),
        'duration_minutes': ride.durationMinutes,
        'price': ride.priceUSD,
        'passengers': passengers,
        'reference_id': reference,
        'status': 'confirmed',
        'partner_listing_id': ride.partnerListingId,
        if (ride.hasRoutePoints) ...{
          'pickup_lat': ride.pickupLat,
          'pickup_lng': ride.pickupLng,
          'dropoff_lat': ride.dropoffLat,
          'dropoff_lng': ride.dropoffLng,
        },
        if (paymentAttemptId != null) 'payment_attempt_id': paymentAttemptId,
      });
      return TransferModel.fromJson(
          answer.data['transfer'] as Map<String, dynamic>);
    });
    if (result.isSuccess) BookingChanges.instance.report();
    return result;
  }
}

import 'package:geolocator/geolocator.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/current_location_service.dart';
import 'package:scoutly/features/transfers/data/transfers_repository.dart';
import 'package:scoutly/models/transfer_model.dart';

TransferModel ride(Map<String, Object?> more) => TransferModel.fromJson({
      'id': '7',
      'vehicle_type': 'sedan',
      'vehicle_name': 'Toyota Camry',
      'provider_name': 'Libya Cars',
      'max_passengers': 4,
      'duration_minutes': 150,
      'price': 45,
      ...more,
    });

class FakeTransfersRepository implements TransfersRepository {
  final calls = <String>[];

  /// Null means the phone does not tell where it is.
  (double, double)? here = (32.37, 15.09);
  CurrentLocationError locationError = CurrentLocationError.permissionDenied;
  Future<String?> Function(double latitude, double longitude) onAddress =
      (_, __) async => 'Tripoli street';
  Future<List<TransferModel>> Function() onRides = () async => [ride(const {})];
  ApiResult<bool> free = ApiResult.success(true);
  ApiResult<TransferModel>? answer;
  TransferModel? booked;

  @override
  Future<Position> position() async {
    calls.add('position');
    final here = this.here;
    if (here == null) throw CurrentLocationException(locationError);
    return Position(
      latitude: here.$1,
      longitude: here.$2,
      timestamp: DateTime(2027),
      accuracy: 1,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }

  @override
  Future<String?> addressOf(double latitude, double longitude) =>
      onAddress(latitude, longitude);

  @override
  Future<List<TransferModel>> rides({
    required String from,
    required String to,
    required DateTime date,
    required int passengers,
  }) {
    calls.add('rides $from $to ${date.day} $passengers');
    return onRides();
  }

  @override
  Future<ApiResult<bool>> isFree(TransferModel ride) async {
    calls.add('free');
    return free;
  }

  @override
  Future<ApiResult<TransferModel>> book(
    TransferModel ride, {
    required int passengers,
    required String reference,
    int? paymentAttemptId,
  }) async {
    calls.add('book for $passengers paid by $paymentAttemptId');
    booked = ride;
    return answer ?? ApiResult.success(ride);
  }
}

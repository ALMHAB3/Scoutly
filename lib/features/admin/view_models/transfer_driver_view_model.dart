import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/partner_dashboard_model.dart';
import '../data/partner_repository.dart';

/// The ride id in a partner reservation id such as "transfer-42".
int? transferIdFromReservation(String reservationId) {
  final match = RegExp(r'^transfer-(\d+)$').firstMatch(reservationId);
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// The id of a ride that can still get a driver; null for finished or
/// cancelled ones and for other reservations.
int? rideWithoutEnd(PartnerReservation reservation) =>
    reservation.type != 'transfer' ||
            const {'cancelled', 'canceled', 'completed'}
                .contains(reservation.status.toLowerCase())
        ? null
        : transferIdFromReservation(reservation.id);

enum DriverField { name, phone, plate, color, photo }

enum DriverProblem { missing, invalid }

/// The driver and car of one ride. The customer sees them on the ride screen.
class TransferDriverViewModel extends ViewModel {
  TransferDriverViewModel(
    this.transferId, {
    PartnerRepository partner = const PartnerRepository(),
  }) : _partner = partner;

  final int transferId;
  final PartnerRepository _partner;
  final _texts = <DriverField, String>{};

  bool get isLoading => _loading;
  bool _loading = true;

  bool get isSaving => _saving;
  bool _saving = false;

  String text(DriverField field) => _texts[field] ?? '';

  void write(DriverField field, String text) {
    _texts[field] = text;
    notifyListeners();
  }

  bool get isAssigned => text(DriverField.name).isNotEmpty;

  Future<ApiResult<Object?>> load() async {
    final result = await _partner.driver(transferId);
    if (result.data case final driver?) {
      String known(String key) => '${driver[key] ?? ''}';
      _texts.addAll({
        DriverField.name: known('driver_name'),
        DriverField.phone: known('driver_phone'),
        DriverField.plate: known('vehicle_plate'),
        DriverField.color: known('vehicle_color'),
        DriverField.photo: known('driver_photo_url'),
      });
    }
    _loading = false;
    notifyListeners();
    return result;
  }

  DriverProblem? problem(DriverField field) {
    final text = this.text(field).trim();
    if (text.isEmpty) {
      return switch (field) {
        DriverField.color || DriverField.photo => null,
        _ => DriverProblem.missing,
      };
    }
    final isValid = switch (field) {
      DriverField.phone => RegExp(r'^\+?[0-9 ()-]{6,20}$').hasMatch(text),
      DriverField.photo => text.startsWith('https://'),
      _ => true,
    };
    return isValid ? null : DriverProblem.invalid;
  }

  /// Null when nothing was sent: a field is wrong or it is being stored.
  Future<ApiResult<void>?> save() async =>
      DriverField.values.any((field) => problem(field) != null)
          ? null
          : _assign((field) => text(field).trim());

  /// Takes the driver off the ride.
  Future<ApiResult<void>?> remove() => _assign((_) => '');

  Future<ApiResult<void>?> _assign(String Function(DriverField) text) async {
    if (_saving) return null;
    _saving = true;
    notifyListeners();
    final result = await _partner.assignDriver(
      transferId,
      name: text(DriverField.name),
      phone: text(DriverField.phone),
      plate: text(DriverField.plate),
      color: text(DriverField.color),
      photoUrl: text(DriverField.photo),
    );
    _saving = false;
    notifyListeners();
    return result;
  }
}

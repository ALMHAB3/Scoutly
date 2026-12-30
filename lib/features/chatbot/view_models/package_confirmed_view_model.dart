import '../../../core/mvvm/view_model.dart';
import '../../../core/services/currency_service.dart';
import '../../flight_booking/view_models/ticket_saving.dart';
import '../data/package_repository.dart';

/// The page after a package was booked.
class PackageConfirmedViewModel extends ViewModel with TicketSaving {
  PackageConfirmedViewModel(
      {PackageRepository packages = const PackageRepository()})
      : _packages = packages {
    follow(CurrencyService.instance);
    follow(_packages.livePayments);
  }

  final PackageRepository _packages;

  /// The server said that no payment is real.
  bool get isSimulated => _packages.livePayments.value == false;
}

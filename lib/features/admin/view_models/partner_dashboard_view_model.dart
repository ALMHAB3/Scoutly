import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/partner_dashboard_model.dart';
import '../data/partner_repository.dart';

enum PartnerSection { overview, listings, reservations, customers }

/// A partner company's own dashboard.
class PartnerDashboardViewModel extends ViewModel {
  PartnerDashboardViewModel({
    PartnerRepository partner = const PartnerRepository(),
    Duration ratingDelay = const Duration(seconds: 2),
  })  : _partner = partner,
        _ratingDelay = ratingDelay;

  final PartnerRepository _partner;
  final Duration _ratingDelay;

  bool get isPartner => _partner.user?.isPartner ?? false;
  String get name => _partner.user?.name ?? '';

  /// The only type of listing this partner adds.
  String get listingType => switch (_partner.user?.partnerServiceType) {
        'airline' => 'flight',
        'car' => 'car',
        'transfer' => 'transfer',
        'travel' => 'package',
        _ => 'hotel',
      };

  PartnerSection get section => _section;
  PartnerSection _section = PartnerSection.overview;

  /// Null until it is read.
  PartnerDashboardData? get overview => _overview;
  PartnerDashboardData? _overview;

  List<PartnerListing> get listings => _listings;
  List<PartnerListing> _listings = const [];

  List<PartnerReservation> get reservations => _reservations;
  List<PartnerReservation> _reservations = const [];

  List<AdminCustomer> get customers => _customers;
  List<AdminCustomer> _customers = const [];

  bool get isLoading => _loading;
  bool _loading = true;

  bool get isLoadingSection => _loadingSection;
  bool _loadingSection = false;

  bool get hasFailed => _failed;
  bool _failed = false;

  Future<void> load() async {
    _loading = true;
    _failed = false;
    notifyListeners();
    await _read(_partner.dashboard, (data) => _overview = data);
    _loading = false;
    notifyListeners();
  }

  /// Opens a section; what it shows is read the first time only.
  Future<void> select(PartnerSection section) async {
    _section = section;
    _failed = false;
    final isKnown = switch (section) {
      PartnerSection.overview => true,
      PartnerSection.listings => _listings.isNotEmpty,
      PartnerSection.reservations => _reservations.isNotEmpty,
      PartnerSection.customers => _customers.isNotEmpty,
    };
    _loadingSection = !isKnown;
    notifyListeners();
    if (isKnown) return;
    await _readSection(section);
    _loadingSection = false;
    notifyListeners();
  }

  Future<void> refresh() async {
    await load();
    if (!_failed && !isDisposed) await _readSection(_section);
  }

  Future<ApiResult<PartnerListing>> save(PartnerListing listing) async {
    final result = await _partner.save(listing);
    if (result.isSuccess) {
      unawaited(_readAgain(
          unratedHotel: listing.type == 'hotel' ? result.data?.id : null));
    }
    return result;
  }

  /// Pauses an active listing, or the other way round.
  Future<ApiResult<void>> toggle(PartnerListing listing) async {
    final result = await _partner.setActive(listing, !listing.active);
    if (result.isSuccess) unawaited(_readAgain());
    return result;
  }

  Future<void> _readAgain({int? unratedHotel}) async {
    if (isDisposed) return;
    await _readSection(PartnerSection.listings);
    if (isDisposed) return;
    if (unratedHotel != null) unawaited(_awaitRating(unratedHotel));
    await load();
  }

  /// The server asks Google for a hotel's rating after storing the hotel.
  Future<void> _awaitRating(int id) async {
    for (var attempt = 0; attempt < 4; attempt++) {
      await Future<void>.delayed(_ratingDelay);
      if (isDisposed) return;
      if (!await _readSection(PartnerSection.listings)) return;
      final hotel = _listings.where((item) => item.id == id).firstOrNull;
      if (hotel == null ||
          hotel.googleRating > 0 ||
          hotel.googleReviewCount > 0) {
        return;
      }
    }
  }

  Future<bool> _readSection(PartnerSection section) => switch (section) {
        PartnerSection.overview => Future.value(true),
        PartnerSection.listings =>
          _read(_partner.listings, (data) => _listings = data),
        PartnerSection.reservations =>
          _read(_partner.reservations, (data) => _reservations = data),
        PartnerSection.customers =>
          _read(_partner.customers, (data) => _customers = data),
      };

  Future<bool> _read<T>(
    Future<ApiResult<T>> Function() read,
    void Function(T data) keep,
  ) async {
    final data = (await read()).data;
    if (data == null) {
      _failed = true;
    } else {
      keep(data);
    }
    notifyListeners();
    return data != null;
  }
}

import 'dart:async';

import '../../../core/mvvm/list_view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/announcement_model.dart';
import '../../../models/attraction_model.dart';
import '../../../models/flight_model.dart';
import '../../../models/travel_package_model.dart';
import '../data/admin_catalog_repository.dart';
import '../data/announcements_repository.dart';

/// Entries of the catalog; read again after every stored change.
abstract class AdminCatalogViewModel<T> extends ListViewModel<T> {
  AdminCatalogViewModel(this._catalog, super.load);

  final AdminCatalogRepository _catalog;

  /// Adds the entry, or replaces the one with this id.
  Future<ApiResult<void>> save(T entry, {String? id});

  Future<ApiResult<void>> delete(String id);

  Future<ApiResult<void>> _store(Future<ApiResult<void>> change) async {
    final result = await change;
    if (result.isSuccess && !isDisposed) unawaited(reload());
    return result;
  }
}

class AdminMonumentsViewModel extends AdminCatalogViewModel<AttractionModel> {
  AdminMonumentsViewModel({
    AdminCatalogRepository catalog = const AdminCatalogRepository(),
  }) : super(catalog, catalog.monuments);

  @override
  Future<ApiResult<void>> save(AttractionModel entry, {String? id}) =>
      _store(_catalog.saveMonument(entry, id: id));

  @override
  Future<ApiResult<void>> delete(String id) =>
      _store(_catalog.deleteMonument(id));
}

class AdminOffersViewModel extends AdminCatalogViewModel<TravelPackage> {
  AdminOffersViewModel({
    AdminCatalogRepository catalog = const AdminCatalogRepository(),
    AnnouncementsRepository announcements = const AnnouncementsRepository(),
  })  : _announcements = announcements,
        super(catalog, catalog.offers);

  final AnnouncementsRepository _announcements;

  /// Flights an offer can include.
  List<FlightModel> get flights => _flights;
  List<FlightModel> _flights = const [];

  @override
  Future<ApiResult<List<TravelPackage>>> load() async {
    final offers = await super.load();
    final flights = await _catalog.flights();
    _flights = flights.data ?? _flights;
    return offers.isSuccess && flights.isFailure
        ? ApiResult.failure(flights.errorMessage!)
        : offers;
  }

  @override
  Future<ApiResult<void>> save(TravelPackage entry, {String? id}) =>
      _store(_catalog.saveOffer(entry, id: id));

  @override
  Future<ApiResult<void>> delete(String id) => _store(_catalog.deleteOffer(id));

  /// Ready programs to start an offer from.
  Future<List<TravelPackage>> templates() => _catalog.templates();

  /// An offer has one announcement: the one it has, or a draft for it.
  Future<ApiResult<Announcement>> announcementOf(TravelPackage offer) async {
    final draft = Announcement.forOffer(offer);
    if (!(offer.announced ?? false)) return ApiResult.success(draft);
    final all = await _announcements.all();
    if (all.isFailure) return ApiResult.failure(all.errorMessage!);
    final ofOffer = all.data!.where((item) =>
        item.target == AnnouncementTarget.offer && item.offerId == offer.id);
    return ApiResult.success(ofOffer
            .where((item) => const {'live', 'scheduled'}.contains(item.status))
            .firstOrNull ??
        ofOffer.firstOrNull ??
        draft);
  }
}

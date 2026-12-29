import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/legacy_attraction_review_model.dart';

/// Partner companies, as the administrator manages them.
class AdminPartnersRepository {
  const AdminPartnersRepository();

  ApiService get _api => ApiService.instance;

  Future<ApiResult<List<AdminPartner>>> all() => _api.getAdminPartners();

  /// Attraction partners from before places were managed in the catalog.
  Future<ApiResult<List<LegacyAttractionPartner>>> legacyAttractions() =>
      _api.getAdminLegacyAttractionPartners();

  Future<ApiResult<void>> add({
    required String name,
    required String email,
    required String serviceType,
  }) =>
      _api.addAdminPartner(name: name, email: email, serviceType: serviceType);

  Future<ApiResult<void>> disable(int id) => _api.disableAdminPartner(id);

  Future<ApiResult<void>> activate(int id) => _api.activateAdminPartner(id);

  /// Decides what becomes of an old partner's listings and closes the account.
  Future<ApiResult<void>> retire(
          int id, List<Map<String, dynamic>> listingDecisions) =>
      _api.reviewAndRetireLegacyAttractionPartner(
          id: id, listingDecisions: listingDecisions);
}

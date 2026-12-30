import '../../../core/api/api_client.dart';
import '../../../core/services/api_result.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/legacy_attraction_review_model.dart';

/// Partner companies, as the administrator manages them.
class AdminPartnersRepository {
  const AdminPartnersRepository();

  static ApiClient get _api => ApiClient.instance;

  static const _path = '/admin/partners';

  Future<ApiResult<List<AdminPartner>>> all() =>
      _api.list(_path, 'partners', AdminPartner.fromJson);

  /// Attraction partners from before places were managed in the catalog.
  Future<ApiResult<List<LegacyAttractionPartner>>> legacyAttractions() =>
      _api.list('$_path/legacy-attractions', 'partners',
          LegacyAttractionPartner.fromJson);

  Future<ApiResult<void>> add({
    required String name,
    required String email,
    required String serviceType,
  }) =>
      _api.save(
          _path, {'name': name, 'email': email, 'service_type': serviceType});

  Future<ApiResult<void>> disable(int id) =>
      _api.send((http) => http.delete('$_path/$id'));

  Future<ApiResult<void>> activate(int id) =>
      _api.send((http) => http.post('$_path/$id/activate'));

  /// Decides what becomes of an old partner's listings and closes the account.
  Future<ApiResult<void>> retire(
          int id, List<Map<String, dynamic>> listingDecisions) =>
      _api.send((http) => http.post('$_path/$id/attraction-review',
          data: {'approved': true, 'listings': listingDecisions}));
}

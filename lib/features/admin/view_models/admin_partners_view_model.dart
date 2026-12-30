import 'dart:async';

import '../../../core/mvvm/list_view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/attraction_model.dart';
import '../../../models/legacy_attraction_review_model.dart';
import '../data/admin_catalog_repository.dart';
import '../data/admin_partners_repository.dart';

/// Partner companies, and the old attraction accounts that are being closed.
class AdminPartnersViewModel extends ListViewModel<AdminPartner> {
  AdminPartnersViewModel({
    AdminPartnersRepository partners = const AdminPartnersRepository(),
    AdminCatalogRepository catalog = const AdminCatalogRepository(),
  })  : _partners = partners,
        _catalog = catalog,
        super(partners.all);

  final AdminPartnersRepository _partners;
  final AdminCatalogRepository _catalog;

  /// Without the attraction accounts: those are in [legacy].
  Iterable<AdminPartner> get listed => (items ?? const <AdminPartner>[])
      .where((partner) => partner.serviceType.toLowerCase() != 'attraction');

  List<LegacyAttractionPartner> get legacy => _legacy;
  List<LegacyAttractionPartner> _legacy = const [];

  String? get legacyError => _legacyError;
  String? _legacyError;

  bool get isSaving => _saving;
  bool _saving = false;

  static bool isEmail(String text) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text.trim());

  @override
  Future<ApiResult<List<AdminPartner>>> load() async {
    final partners = await super.load();
    final legacy = await _partners.legacyAttractions();
    _legacy = legacy.data ?? _legacy;
    _legacyError = legacy.errorMessage;
    return partners;
  }

  Future<ApiResult<void>> add({
    required String name,
    required String email,
    required String serviceType,
  }) =>
      _store(_partners.add(name: name, email: email, serviceType: serviceType));

  Future<ApiResult<void>> disable(int id) => _store(_partners.disable(id));

  Future<ApiResult<void>> activate(int id) => _store(_partners.activate(id));

  /// The places an old listing can be joined with.
  Future<ApiResult<List<AttractionModel>>> places() => _catalog.monuments();

  Future<ApiResult<void>> retire(
          int id, List<Map<String, dynamic>> listingDecisions) =>
      _store(_partners.retire(id, listingDecisions));

  Future<ApiResult<void>> _store(Future<ApiResult<void>> change) async {
    _saving = true;
    notifyListeners();
    final result = await change;
    _saving = false;
    notifyListeners();
    if (result.isSuccess && !isDisposed) unawaited(reload());
    return result;
  }
}

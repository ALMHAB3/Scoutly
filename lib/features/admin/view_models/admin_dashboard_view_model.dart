import 'dart:async';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/user_model.dart';
import '../data/admin_dashboard_repository.dart';

/// In the order of the navigation.
enum AdminSection {
  overview,
  popularity,
  partners,
  offers,
  reservations,
  customers,
}

/// The tabs of [AdminSection.offers].
enum AdminCatalogKind { monuments, offers, announcements }

/// The administrator's start page. Partners and offers have view models of
/// their own.
class AdminDashboardViewModel extends ViewModel {
  AdminDashboardViewModel({
    AdminDashboardRepository dashboard = const AdminDashboardRepository(),
  }) : _dashboard = dashboard;

  final AdminDashboardRepository _dashboard;

  /// Null for everyone who is not an administrator.
  UserModel? get admin {
    final user = _dashboard.user;
    return user?.isAdmin == true ? user : null;
  }

  AdminSection get section => _section;
  AdminSection _section = AdminSection.overview;

  AdminCatalogKind get catalogKind => _catalogKind;
  AdminCatalogKind _catalogKind = AdminCatalogKind.offers;
  set catalogKind(AdminCatalogKind kind) {
    _catalogKind = kind;
    notifyListeners();
  }

  AdminDashboardData? get overview => _overview;
  AdminDashboardData? _overview;

  AdminAttractionPopularity? get popularity => _popularity;
  AdminAttractionPopularity? _popularity;

  List<AdminReservation> get reservations => _reservations;
  List<AdminReservation> _reservations = const [];

  /// The customers [customerQuery] looks for.
  List<AdminCustomer> get customers {
    final query = _customerQuery.trim().toLowerCase();
    return _customers
        .where((customer) =>
            customer.name.toLowerCase().contains(query) ||
            customer.email.toLowerCase().contains(query))
        .toList();
  }

  List<AdminCustomer> _customers = const [];

  String _customerQuery = '';
  set customerQuery(String query) {
    _customerQuery = query;
    notifyListeners();
  }

  /// Only a number on a button: when it cannot be read, it is left out.
  int get pendingRequests => _pendingRequests;
  int _pendingRequests = 0;

  /// The last count that could be read.
  int? _knownRequests;

  bool get isLoading => _loading;
  bool _loading = true;

  bool get isLoadingSection => _loadingSection;
  bool _loadingSection = false;

  String? get error => _error;
  String? _error;

  /// The server refused because of who is signed in.
  bool get accessDenied =>
      _error != null &&
      (_error!.contains('403') ||
          _error!.toLowerCase().contains('administrator'));

  /// Reads the overview.
  Future<void> load() async {
    _loading = true;
    _error = null;
    notifyListeners();
    unawaited(countRequests());
    await _keep(_dashboard.overview(), (data) => _overview = data);
    _loading = false;
    notifyListeners();
  }

  /// True when requests arrived since the last count. Those that waited
  /// before the page opened are not news.
  Future<bool> countRequests() async {
    final count = (await _dashboard.pendingRequests()).data;
    final known = _knownRequests;
    _pendingRequests = count ?? 0;
    _knownRequests = count ?? known;
    notifyListeners();
    return count != null && known != null && count > known;
  }

  /// Opens a section and reads it the first time.
  Future<void> select(AdminSection section) async {
    _section = section;
    _error = null;
    final isKnown = switch (section) {
      AdminSection.popularity => _popularity != null,
      AdminSection.reservations => _reservations.isNotEmpty,
      AdminSection.customers => _customers.isNotEmpty,
      _ => true,
    };
    if (!isKnown) _loadingSection = true;
    notifyListeners();
    if (isKnown) return;
    await _read(section);
    _loadingSection = false;
    notifyListeners();
  }

  /// Reads the overview and the open section again.
  Future<void> refresh() async {
    await load();
    if (isDisposed) return;
    await _read(_section);
    notifyListeners();
  }

  Future<void> _read(AdminSection section) => switch (section) {
        AdminSection.popularity =>
          _keep(_dashboard.popularity(), (data) => _popularity = data),
        AdminSection.reservations =>
          _keep(_dashboard.reservations(), (data) => _reservations = data),
        AdminSection.customers =>
          _keep(_dashboard.customers(), (data) => _customers = data),
        _ => Future.value(),
      };

  Future<void> _keep<T>(
      Future<ApiResult<T>> reading, void Function(T data) keep) async {
    final result = await reading;
    if (result.data case final data?) {
      keep(data);
    } else {
      _error = result.errorMessage;
    }
  }
}

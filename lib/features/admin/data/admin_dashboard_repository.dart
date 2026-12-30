import '../../../core/services/api_result.dart';
import '../../../core/services/api_service.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/user_model.dart';

/// Figures, reservations and customers for the administrator.
class AdminDashboardRepository {
  const AdminDashboardRepository();

  ApiService get _api => ApiService.instance;

  /// Who is signed in.
  UserModel? get user => _api.currentUser;

  Future<ApiResult<AdminDashboardData>> overview() => _api.getAdminDashboard();

  /// How many customer requests wait for a decision.
  Future<ApiResult<int>> pendingRequests() => _api.getPendingRequestCount();

  Future<ApiResult<AdminAttractionPopularity>> popularity() =>
      _api.getAdminAttractionPopularity();

  Future<ApiResult<List<AdminReservation>>> reservations() =>
      _api.getAdminReservations();

  Future<ApiResult<List<AdminCustomer>>> customers() =>
      _api.getAdminCustomers();
}

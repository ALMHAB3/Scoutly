import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/services/api_result.dart';
import '../../../models/admin_dashboard_model.dart';
import '../../../models/user_model.dart';

/// Figures, reservations and customers for the administrator.
class AdminDashboardRepository {
  const AdminDashboardRepository();

  static ApiClient get _api => ApiClient.instance;

  /// Who is signed in.
  UserModel? get user => Session.instance.user;

  Future<ApiResult<AdminDashboardData>> overview() =>
      _api.request((http) async {
        final answer = await http.get('/admin/dashboard');
        return AdminDashboardData.fromJson(answer.data as Map<String, dynamic>);
      });

  /// How many customer requests wait for a decision.
  Future<ApiResult<int>> pendingRequests() => _api.request((http) async {
        final counts = (await http.get('/admin/requests/pending')).data as Map;
        return counts.values.fold<int>(0, (sum, n) => sum + (n as num).toInt());
      });

  Future<ApiResult<AdminAttractionPopularity>> popularity() =>
      _api.request((http) async {
        final answer = await http.get('/admin/attractions/popularity');
        return AdminAttractionPopularity.fromJson(
            answer.data as Map<String, dynamic>);
      });

  Future<ApiResult<List<AdminReservation>>> reservations() => _api.list(
      '/admin/reservations', 'reservations', AdminReservation.fromJson);

  Future<ApiResult<List<AdminCustomer>>> customers() =>
      _api.list('/admin/customers', 'customers', AdminCustomer.fromJson);
}

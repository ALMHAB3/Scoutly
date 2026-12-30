import '../../../core/api/api_client.dart';
import '../../../core/services/api_result.dart';

/// The administrator's decision on the request [id] of the ones at [path]. A
/// refusal carries its reason.
Future<ApiResult<void>> sendReview(String path, int id,
        {required bool approve, String? note}) =>
    ApiClient.instance.send((http) => approve
        ? http.post('$path/$id/approve')
        : http.post('$path/$id/reject', data: {'note': note ?? ''}));

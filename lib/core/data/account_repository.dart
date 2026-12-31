import '../../models/user_model.dart';
import '../api/api_client.dart';

/// The account that is signed in, as the server knows it now.
class AccountRepository {
  const AccountRepository();

  /// Throws without a connection or a valid session.
  Future<UserModel> read() async {
    final answer = await ApiClient.instance.http.get('/auth/me');
    return UserModel.fromJson(answer.data['user'] as Map<String, dynamic>);
  }
}

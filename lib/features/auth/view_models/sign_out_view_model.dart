import '../../../core/mvvm/view_model.dart';
import '../data/auth_repository.dart';

/// Signs out from any page that offers it.
class SignOutViewModel extends ViewModel {
  SignOutViewModel({AuthRepository auth = const AuthRepository()})
      : _auth = auth;

  final AuthRepository _auth;

  Future<void> signOut() => _auth.signOut();
}

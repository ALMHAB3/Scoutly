import '../../../core/mvvm/view_model.dart';
import '../../../models/user_model.dart';
import '../../auth/data/auth_repository.dart';
import '../data/profile_repository.dart';

/// The page of the people who run the service.
enum AccountDashboard { admin, partner }

class ProfileViewModel extends ViewModel {
  ProfileViewModel({
    ProfileRepository profile = const ProfileRepository(),
    AuthRepository auth = const AuthRepository(),
  })  : _profile = profile,
        _auth = auth;

  final ProfileRepository _profile;
  final AuthRepository _auth;

  UserModel? get user => _profile.user;

  AccountDashboard? get dashboard {
    final user = this.user;
    if (user == null) return null;
    if (user.isPartner) return AccountDashboard.partner;
    return user.isAdmin ? AccountDashboard.admin : null;
  }

  /// Trip requests and their passports belong to customers only.
  bool get isCustomer => user != null && dashboard == null;

  /// Shows the name, user name and photo that were just saved.
  void showChanges() => notifyListeners();

  /// Reads the account again after a pull. False when there was no answer.
  Future<bool> refresh() async {
    final result = await _profile.readAccount();
    notifyListeners();
    return result.isSuccess;
  }

  Future<void> signOut() => _auth.signOut();
}

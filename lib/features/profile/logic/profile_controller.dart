import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/api_result.dart';
import '../../../models/passport_profile.dart';
import '../../../models/trip_model.dart';
import '../../../models/user_model.dart';

class ProfileController extends ChangeNotifier {
  final _api = ApiService.instance;

  UserModel? get currentUser => _api.currentUser;
  bool isLoading = false;
  String? errorMessage;

  static int countNonCancelledFlights(Iterable<TripModel> flights) => flights
      .where((flight) => flight.status.toLowerCase() != 'cancelled')
      .length;

  Future<bool> updateProfile({
    required String name,
    required String phone,
    String? username,
    XFile? photo,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final result = await _api.updateProfile(
          name: name, phone: phone, username: username, photo: photo);
      errorMessage = result.isFailure ? result.errorMessage : null;
      return result.isSuccess;
    } catch (e) {
      errorMessage = userErrorText(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> changePassword(
      {required String current, required String newPass}) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final result =
          await _api.changePassword(current: current, newPass: newPass);
      errorMessage = result.isFailure ? result.errorMessage : null;
      return result.isSuccess;
    } catch (e) {
      errorMessage = userErrorText(e);
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<ApiResult<PassportProfile>> loadPassportProfile() =>
      _api.getPassportProfile();

  Future<ApiResult<Uint8List>> loadPassportImage() => _api.getPassportImage();

  Future<ApiResult<PassportProfile>> savePassportProfile({
    required String fullName,
    required String dateOfBirth,
    required String gender,
    required String nationality,
    required String passportNumber,
    required String issuingCountry,
    required String passportExpiry,
    XFile? passportPhoto,
  }) =>
      _api.savePassportProfile(
        fullName: fullName,
        dateOfBirth: dateOfBirth,
        gender: gender,
        nationality: nationality,
        passportNumber: passportNumber,
        issuingCountry: issuingCountry,
        passportExpiry: passportExpiry,
        passportPhoto: passportPhoto,
      );

  Future<ApiResult<void>> deletePassportProfile() =>
      _api.deletePassportProfile();
}

import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/core/services/api_service.dart';
import 'package:scoutly/features/auth/data/auth_repository.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/notifications/data/notifications_store.dart';
import 'package:scoutly/global_widgets/locale_controller.dart';
import 'package:scoutly/l10n/app_localizations.dart';
import 'package:scoutly/models/favorite_place.dart';
import 'package:scoutly/models/notification_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const auth = AuthRepository();

  test('two refusals are told apart from the others', () {
    final l10n = lookupAppLocalizations(LocaleController.instance.locale);
    for (final (message, problem) in [
      (l10n.usernameTaken, AuthProblem.usernameTaken),
      (l10n.errorResetCodeInvalid, AuthProblem.invalidResetCode),
      ('anything else', null),
    ]) {
      expect(auth.problemOf(ApiResult.failure(message)), problem);
    }
    expect(auth.problemOf(ApiResult.success()), isNull);
  });

  test("the account's data does not stay for the next one", () async {
    SharedPreferences.setMockInitialValues({});
    ApiService.instance.currentUser = null;
    await FavoritesStore.instance.toggle(const FavoritePlace(
        id: '1', title: 'x', subtitle: '', type: 'attraction'));
    await NotificationsStore.instance
        .add(kind: NotifKind.reminder, title: 'x', subtitle: '');
    AuthRepository.forgetAccount();
    expect(FavoritesStore.instance.all, isEmpty);
    expect(NotificationsStore.instance.all, isEmpty);
  });
}

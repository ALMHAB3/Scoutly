import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/features/favorites/data/favorites_store.dart';
import 'package:scoutly/features/favorites/view_models/favorites_view_model.dart';
import 'package:scoutly/models/favorite_place.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _castle = FavoritePlace(
    id: 'a:1', title: 'Red Castle', subtitle: 'Tripoli', type: 'attraction');
const _cafe =
    FavoritePlace(id: 'c:2', title: 'Cafe', subtitle: 'Misrata', type: 'cafe');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FavoritesStore.instance.clear();
  });
  tearDown(FavoritesStore.instance.clear);

  test('it shows what is saved anywhere in the app, the newest first',
      () async {
    final favorites = FavoritesViewModel();
    addTearDown(favorites.dispose);
    expect(favorites.places, isEmpty);
    var changes = 0;
    favorites.addListener(() => changes++);
    await FavoritesStore.instance.toggle(_castle);
    await FavoritesStore.instance.toggle(_cafe);
    expect(favorites.places.map((place) => place.id), ['c:2', 'a:1']);
    expect(changes, 2);
  });

  test('a removed place is gone everywhere', () async {
    await FavoritesStore.instance.toggle(_castle);
    final favorites = FavoritesViewModel();
    addTearDown(favorites.dispose);
    await favorites.remove(_castle);
    expect(favorites.places, isEmpty);
    expect(FavoritesStore.instance.isFavorite('a:1'), isFalse);
  });
}

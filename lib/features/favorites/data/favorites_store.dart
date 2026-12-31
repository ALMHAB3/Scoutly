import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/api/api_client.dart';
import '../../../core/api/session.dart';
import '../../../core/services/api_result.dart';
import '../../../core/utils/json_values.dart';
import '../../../models/favorite_place.dart';

/// The places the account saved, on the device and on the server.
class FavoritesStore extends ChangeNotifier {
  static final FavoritesStore instance = FavoritesStore._();
  FavoritesStore._();

  final List<FavoritePlace> _favorites = [];

  /// Counts what the customer changed, so that an older answer of the server
  /// does not undo it.
  int _changes = 0;

  /// Each account on the device has a list of its own.
  String get _key => 'favorites_v2_${Session.instance.user?.email ?? 'guest'}';

  List<FavoritePlace> get all => List.unmodifiable(_favorites);

  bool isFavorite(String id) => _favorites.any((f) => f.id == id);

  /// One-time flag per account: device favorites saved before server sync
  /// existed are uploaded once, then the server is the source of truth.
  String get _uploadedKey => '${_key}_uploaded_to_server';

  /// Changes the server has not accepted yet; they are sent again on the
  /// next load instead of being overwritten by the server's list.
  String get _unsentKey => '${_key}_unsent';
  String get _unsentRemovalsKey => '${_key}_unsent_removals';

  Future<void> _remember(String listKey, String id,
      {required bool unsent}) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = {...?prefs.getStringList(listKey)};
    if (unsent ? ids.add(id) : ids.remove(id)) {
      await prefs.setStringList(listKey, ids.toList());
    }
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final keyAtLoad = _key;
    final raw = prefs.getStringList(keyAtLoad) ?? [];
    _favorites
      ..clear()
      ..addAll(decodeCachedRows(raw, FavoritePlace.fromJson));
    notifyListeners();
    await _syncFromServer(prefs, keyAtLoad);
  }

  /// Reads the server's list again after a pull; the present one stays without
  /// an answer. False when there was none.
  Future<bool> refresh() async =>
      _syncFromServer(await SharedPreferences.getInstance(), _key);

  Future<bool> _syncFromServer(
      SharedPreferences prefs, String keyAtLoad) async {
    if (!Session.instance.savesOnServer) return true;
    final changesAtLoad = _changes;
    final result = await _fetch();
    if (_key != keyAtLoad) return true;
    if (!result.isSuccess || result.data == null) return false;
    final server = <FavoritePlace>[];
    for (final row in result.data!) {
      try {
        server.add(FavoritePlace.fromJson(row));
      } catch (error) {
        debugPrint('Ignoring invalid server favorite: $error');
      }
    }
    for (final id in [...?prefs.getStringList(_unsentRemovalsKey)]) {
      server.removeWhere((f) => f.id == id);
      final removed = await _delete(id);
      if (_key != keyAtLoad) return true;
      if (removed.isSuccess) {
        await _remember(_unsentRemovalsKey, id, unsent: false);
      }
    }
    final firstUpload = prefs.getBool(_uploadedKey) != true;
    final unsent = {...?prefs.getStringList(_unsentKey)};
    final serverIds = server.map((f) => f.id).toSet();
    for (final local in _favorites
        .where((f) =>
            !serverIds.contains(f.id) && (firstUpload || unsent.contains(f.id)))
        .toList()) {
      final saved = await _send(local);
      if (_key != keyAtLoad) return true;
      server.add(local);
      await _remember(_unsentKey, local.id, unsent: saved.isFailure);
    }
    if (firstUpload) await prefs.setBool(_uploadedKey, true);
    if (_key != keyAtLoad || _changes != changesAtLoad) return true;
    _favorites
      ..clear()
      ..addAll(server);
    notifyListeners();
    await _persist();
    return true;
  }

  /// Forgets the list in memory when the account signs out.
  void clear() {
    _favorites.clear();
    notifyListeners();
  }

  Future<void> toggle(FavoritePlace place) async {
    _changes++;
    final removing = isFavorite(place.id);
    if (removing) {
      _favorites.removeWhere((f) => f.id == place.id);
    } else {
      _favorites.insert(0, place);
    }
    notifyListeners();
    await _persist();
    if (!Session.instance.savesOnServer) return;
    final result = removing ? await _delete(place.id) : await _send(place);
    await _remember(_unsentRemovalsKey, place.id,
        unsent: removing && result.isFailure);
    await _remember(_unsentKey, place.id,
        unsent: !removing && result.isFailure);
    if (result.isFailure) {
      debugPrint(
          'Favorite was kept on this device only: ${result.errorMessage}');
    }
  }

  Future<void> remove(String id) async {
    _changes++;
    _favorites.removeWhere((f) => f.id == id);
    notifyListeners();
    await _persist();
    if (!Session.instance.savesOnServer) return;
    final result = await _delete(id);
    await _remember(_unsentRemovalsKey, id, unsent: result.isFailure);
    await _remember(_unsentKey, id, unsent: false);
    if (result.isFailure) {
      debugPrint(
          'Favorite removal was kept on this device only: ${result.errorMessage}');
    }
  }

  static const _path = '/favorites';

  static Future<ApiResult<List<Map<String, dynamic>>>> _fetch() =>
      ApiClient.instance.list(_path, 'favorites', (row) => row);

  static Future<ApiResult<void>> _send(FavoritePlace place) =>
      ApiClient.instance.save(_path, place.toJson());

  static Future<ApiResult<void>> _delete(String id) => ApiClient.instance
      .send((http) => http.delete(_path, queryParameters: {'id': id}));

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        _key, _favorites.map((f) => jsonEncode(f.toJson())).toList());
  }
}

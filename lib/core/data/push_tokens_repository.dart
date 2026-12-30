import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../services/api_result.dart';

/// The phones that get push messages for the signed-in account.
class PushTokensRepository {
  const PushTokensRepository();

  static const _path = '/users/fcm-token';

  Future<ApiResult<void>> add(String token) =>
      ApiClient.instance.send((http) => http.post(_path, data: {
            'token': token,
            'platform': kIsWeb
                ? 'web'
                : defaultTargetPlatform == TargetPlatform.iOS
                    ? 'ios'
                    : 'android',
          }));

  Future<ApiResult<void>> remove(String token) => ApiClient.instance
      .send((http) => http.delete(_path, data: {'token': token}));
}

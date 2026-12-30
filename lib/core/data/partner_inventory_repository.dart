import 'package:dio/dio.dart' show DioException;
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';

/// What the partners offer, of one type: `car`, `transfer`, `hotel` or
/// `package`.
class PartnerInventoryRepository {
  const PartnerInventoryRepository();

  /// Throws without a connection.
  Future<List<Map<String, dynamic>>> of(String type, {String? city}) async {
    final answer = await ApiClient.instance.http.get(
      '/inventory/$type',
      queryParameters: {
        if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
      },
    );
    return rowsOf(answer.data, 'items');
  }

  /// Nothing, instead of an error, without a connection.
  Future<List<Map<String, dynamic>>> tryOf(String type, {String? city}) async {
    try {
      return await of(type, city: city);
    } on DioException catch (error) {
      debugPrint('Partner $type inventory unavailable: ${error.message}');
      return const [];
    }
  }
}

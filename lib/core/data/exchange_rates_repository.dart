import '../../models/exchange_rates.dart';
import '../api/api_client.dart';

/// What the dollar is worth. Both throw without an answer.
class ExchangeRatesRepository {
  const ExchangeRatesRepository();

  Future<ExchangeRates> all() async {
    final answer = await ApiClient.instance.http.get('/exchange-rates');
    return ExchangeRates.fromJson(Map<String, dynamic>.from(answer.data));
  }

  /// The dinar rate that the administrator keeps.
  Future<double> dinarsPerDollar() async {
    final answer = await ApiClient.instance.http.get('/exchange-rates/lyd');
    return dinarRateOf(answer.data);
  }
}

/// The rate in an answer of the server.
double dinarRateOf(Object? answer) {
  final rate = double.tryParse('${answer is Map ? answer['rate'] : null}');
  if (rate == null || !rate.isFinite || rate <= 0) {
    throw const FormatException('Invalid LYD rate');
  }
  return rate;
}

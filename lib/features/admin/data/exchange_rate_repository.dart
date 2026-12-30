import '../../../core/api/api_client.dart';
import '../../../core/constants/currency_rates.dart';
import '../../../core/data/exchange_rates_repository.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/currency_service.dart';

/// The dinar rate the whole app shows prices with.
class ExchangeRateRepository {
  const ExchangeRateRepository();

  /// The rate this device uses now.
  double get unitsPerUsd => LydRate.unitsPerUsd;

  /// Takes over the stored rate; keeps the current one when it cannot.
  Future<void> refresh() => CurrencyService.instance.refreshLydRate();

  /// Returns the rate as it was stored.
  Future<ApiResult<double>> save(double rate) =>
      ApiClient.instance.request((http) async {
        final answer =
            await http.put('/admin/settings/lyd-rate', data: {'rate': rate});
        return dinarRateOf(answer.data);
      });
}

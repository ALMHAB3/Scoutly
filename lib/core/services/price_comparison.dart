import 'package:flutter/foundation.dart';
import '../constants/currency_rates.dart';
import '../data/exchange_rates_repository.dart';
import '../../models/exchange_rates.dart';
import 'currency_service.dart';

/// Shared by result controllers; no booking or settlement code depends on this.
class PriceComparison extends ChangeNotifier {
  static const List<String> supportedCurrencies = ['USD', 'EUR', 'GBP', 'LYD'];
  static Map<String, double> get fallbackUnitsPerUsd => {
        'USD': 1,
        'EUR': 0.92,
        'GBP': 0.79,
        'LYD': LydRate.unitsPerUsd,
      };

  final Future<ExchangeRates> Function() loadRates;
  final DateTime Function() clock;
  ExchangeRates? rates;
  String currency = 'USD';
  bool isLoading = false;
  bool failed = false;
  bool _disposed = false;

  /// When true, [currency] always mirrors the user's profile currency
  /// ([CurrencyService]) — the single source of truth for displayed prices.
  final bool followsProfileCurrency;

  PriceComparison({
    required this.loadRates,
    DateTime Function()? clock,
    String initialCurrency = 'USD',
    this.followsProfileCurrency = false,
  })  : clock = clock ?? DateTime.now,
        currency = supportedCurrencies.contains(initialCurrency.toUpperCase())
            ? initialCurrency.toUpperCase()
            : 'USD' {
    if (followsProfileCurrency) {
      _syncWithProfile();
      CurrencyService.instance.addListener(_syncWithProfile);
    }
  }

  /// Comparison that follows Profile → Preferences → Currency.
  factory PriceComparison.forProfile({
    Future<ExchangeRates> Function()? loadRates,
  }) =>
      PriceComparison(
        loadRates: loadRates ?? const ExchangeRatesRepository().all,
        followsProfileCurrency: true,
      );

  void _syncWithProfile() {
    final code = CurrencyService.instance.selected.code;
    if (supportedCurrencies.contains(code) && currency != code) {
      currency = code;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> refresh() async {
    if (isLoading || _disposed) return;
    isLoading = true;
    notifyListeners();
    try {
      final updated = await loadRates();
      if (_disposed) return;
      rates = updated;
      failed = updated.refreshFailed;
    } catch (_) {
      if (_disposed) return;
      failed = true;
    } finally {
      if (!_disposed) {
        isLoading = false;
        notifyListeners();
      }
    }
  }

  void setCurrency(String value) {
    final normalized = value.trim().toUpperCase();
    if (!supportedCurrencies.contains(normalized)) {
      throw ArgumentError.value(value, 'currency', 'Unsupported currency');
    }
    if (currency == normalized) return;
    currency = normalized;
    notifyListeners();
  }

  List<String> get currencies => supportedCurrencies;

  double? convert(double amount, String from) {
    if (!amount.isFinite || amount < 0) return null;
    final source = from.trim().toUpperCase();
    if (source == currency) return amount;
    final live = rates?.convert(amount, source, currency, clock().toUtc());
    if (rates != null) return live;
    final sourceRate = fallbackUnitsPerUsd[source];
    final targetRate = fallbackUnitsPerUsd[currency];
    if (sourceRate == null || targetRate == null) return null;
    return amount / sourceRate * targetRate;
  }

  /// Unknown prices always go last, even in descending order.
  int compare(double? a, double? b, {bool descending = false}) {
    if (a == null) return b == null ? 0 : 1;
    if (b == null) return -1;
    return descending ? b.compareTo(a) : a.compareTo(b);
  }

  DateTime? oldestDate(Iterable<String> sources) =>
      rates?.oldestDate([...sources, currency], clock().toUtc());

  bool isStale(Iterable<String> sources) {
    final date = oldestDate(sources);
    return date != null &&
        clock().toUtc().difference(date) > const Duration(days: 4);
  }

  @override
  void dispose() {
    _disposed = true;
    if (followsProfileCurrency) {
      CurrencyService.instance.removeListener(_syncWithProfile);
    }
    super.dispose();
  }
}

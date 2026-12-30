import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../data/exchange_rate_repository.dart';

/// Shows and changes the USD -> LYD reference rate.
class LydRateViewModel extends ViewModel {
  LydRateViewModel({
    ExchangeRateRepository rates = const ExchangeRateRepository(),
  }) : _rates = rates;

  final ExchangeRateRepository _rates;

  bool get isSaving => _saving;
  bool _saving = false;

  /// The rate for the text field.
  String get text => (_stored ?? _rates.unitsPerUsd)
      .toStringAsFixed(4)
      .replaceFirst(RegExp(r'\.?0+$'), '');

  /// The rate saved here last.
  double? _stored;

  /// Reads the stored rate, in case this device has an older one.
  Future<void> refresh() => _rates.refresh();

  bool isValid(String text) => _parse(text) != null;

  static double? _parse(String text) {
    final rate = double.tryParse(text.trim());
    return rate == null || rate < 0.1 || rate > 1000 ? null : rate;
  }

  /// Null when the text is not a usable rate or one is being saved already.
  Future<ApiResult<double>?> save(String text) async {
    final rate = _parse(text);
    if (rate == null || _saving) return null;
    _saving = true;
    notifyListeners();
    final result = await _rates.save(rate);
    _saving = false;
    _stored = result.data ?? _stored;
    notifyListeners();
    if (result.isSuccess) await _rates.refresh();
    return result;
  }
}

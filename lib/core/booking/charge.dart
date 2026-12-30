import '../services/currency_service.dart';
import '../utils/money_format.dart';

/// What a customer is charged, in the currency they pay in.
typedef Charge = ({double amount, String currency});

/// [total] in the customer's currency, rounded to its minor units, or in its
/// own currency [from] when there is no exchange rate.
Charge customerCharge(double total, {String from = 'USD'}) {
  final service = CurrencyService.instance;
  final converted = service.convertFrom(total, from);
  final currency =
      converted == null ? from.toUpperCase() : service.selected.code;
  final amount =
      (converted ?? total).toStringAsFixed(currencyDecimalDigits(currency));
  return (amount: double.parse(amount), currency: currency);
}

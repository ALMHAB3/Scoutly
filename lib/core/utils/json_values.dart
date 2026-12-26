/// Lenient readers for values from the server, which may send a number or a
/// yes/no as text.
library;

String stringFromDynamic(dynamic value, [String fallback = '']) =>
    value?.toString() ?? fallback;

int intFromDynamic(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    return int.tryParse(value) ?? double.tryParse(value)?.toInt() ?? fallback;
  }
  return fallback;
}

double doubleFromDynamic(dynamic value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

bool boolFromDynamic(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    switch (value.trim().toLowerCase()) {
      case '1' || 'true' || 'yes':
        return true;
      case '0' || 'false' || 'no':
        return false;
    }
  }
  return fallback;
}

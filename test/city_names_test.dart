import 'package:flutter_test/flutter_test.dart';
import 'package:scoutly/core/utils/city_names.dart';
import 'package:scoutly/l10n/app_localizations_ar.dart';
import 'package:scoutly/l10n/app_localizations_en.dart';

void main() {
  test('server city names read in Arabic and stay as-is in English', () {
    final ar = AppLocalizationsAr();
    final en = AppLocalizationsEn();
    expect(localizedCityName('Misrata', ar), 'مصراتة');
    expect(localizedCityName(' tripoli ', ar), 'طرابلس');
    expect(localizedCityName('Kufra', ar), 'الكفرة');
    expect(localizedCityName('Misrata', en), 'Misrata');
    expect(localizedCityName('Zuwara', ar), 'زوارة');
    expect(localizedCityName('Nowhere', ar), 'Nowhere');
    expect(ar.flightRouteTitle(localizedCityName('Misrata', ar),
            localizedCityName('Tripoli', ar)),
        'من مصراتة إلى طرابلس');
  });
}

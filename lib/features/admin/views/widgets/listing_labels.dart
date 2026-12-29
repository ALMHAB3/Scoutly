import '../../../../l10n/app_localizations.dart';

String attributeLabel(AppLocalizations l10n, String key) => switch (key) {
      'seat_class' => l10n.partnerSeatClass,
      'business_price' => l10n.partnerBusinessPrice,
      'first_price' => l10n.partnerFirstPrice,
      'tax_and_fees_percentage' => l10n.partnerHotelTaxAndFeesPercentage,
      'rating' => l10n.partnerRating,
      'available_rooms' => l10n.partnerHotelAvailableRooms,
      'brand' => l10n.partnerBrand,
      'model' => l10n.partnerModel,
      'category' => l10n.partnerCategory,
      'year' => l10n.partnerYear,
      'seats' => l10n.partnerSeats,
      'transmission' => l10n.partnerTransmission,
      'fuel_type' => l10n.partnerFuelType,
      'pickup_address' ||
      'engine' ||
      'fuel_economy' ||
      'color' ||
      'doors' ||
      'has_bluetooth' =>
        carText(l10n, key),
      'luggage_capacity' => l10n.partnerMaxLuggage,
      'available_vehicles' => l10n.partnerAvailableVehicles,
      'insurance_fee' => l10n.carInsurance,
      'service_fee' => l10n.carServiceFee,
      'has_ac' => l10n.partnerAirConditioning,
      'has_gps' => l10n.partnerGps,
      'vehicle_type' => l10n.partnerVehicleType,
      'max_passengers' => l10n.partnerMaxPassengers,
      'max_luggage' => l10n.partnerMaxLuggage,
      'duration_minutes' => l10n.partnerDurationMinutes,
      'included_services' => l10n.partnerIncludedServices,
      'duration_nights' => l10n.partnerDurationNights,
      'highlights' => l10n.partnerHighlights,
      _ => key.replaceAll('_', ' '),
    };

String choiceLabel(AppLocalizations l10n, String key, String value) {
  return switch ((key, value)) {
    ('category', 'economy') => l10n.economy,
    ('category', 'suv') => l10n.suv,
    ('category', 'luxury') => l10n.luxury,
    ('category', 'electric') => l10n.carTypeElectric,
    ('category', 'van') => l10n.van,
    ('transmission', 'automatic') => l10n.carTransmissionAuto,
    ('transmission', 'manual') => l10n.carTransmissionManual,
    ('fuel_type', 'gasoline') => l10n.carFuelPetrol,
    ('fuel_type', 'diesel') => l10n.carFuelDiesel,
    ('fuel_type', 'hybrid') => l10n.carFuelHybrid,
    ('fuel_type', 'electric') => l10n.carFuelElectric,
    _ => value,
  };
}

/// Texts of the car fields that have no app-wide translation.
String carText(AppLocalizations l10n, String key) {
  final ar = l10n.localeName.startsWith('ar');
  return switch (key) {
    'pickup_address' => ar
        ? 'عنوان الاستلام (الشارع / الفرع)'
        : 'Pickup address (street / branch)',
    'engine' => ar ? 'المحرك (مثال: 2.0L)' : 'Engine (e.g. 2.0L)',
    'fuel_economy' =>
      ar ? 'استهلاك الوقود (مثال: 12 كم/لتر)' : 'Fuel economy (e.g. 12 km/l)',
    'color' => ar ? 'اللون' : 'Color',
    'doors' => ar ? 'عدد الأبواب' : 'Doors',
    'has_bluetooth' => ar ? 'بلوتوث' : 'Bluetooth',
    'pickup_pin' =>
      ar ? 'موقع الاستلام على الخريطة' : 'Pickup point on the map',
    'pickup_pin_hint' => ar
        ? 'حدّد مكان السيارة: استخدم موقعك الحالي وأنت عند السيارة، أو اختره على الخريطة.'
        : 'Set where the car is: use your current location at the car, or choose it on the map.',
    'photo' => ar ? 'صورة السيارة' : 'Car photo',
    'choose_photo' => ar ? 'اختيار صورة' : 'Choose photo',
    'pin_not_set' =>
      ar ? 'حدّد موقع استلام السيارة.' : 'Set the car\'s pickup point.',
    'use_location' => ar ? 'موقعي الحالي' : 'My current location',
    'choose_on_map' => ar ? 'اختر على الخريطة' : 'Choose on map',
    'location_failed' => ar
        ? 'تعذّر تحديد موقعك. فعّل الموقع أو اختر النقطة على الخريطة.'
        : 'Could not get your location. Turn on location or choose on the map.',
    'photo_required' => ar ? 'أضف صورة للسيارة.' : 'Add a photo of the car.',
    'pin_outside_city' => ar
        ? 'موقع الاستلام يجب أن يكون داخل المدينة المختارة، لأن العملاء يرون فقط سيارات مدينتهم.'
        : 'The pickup point must be inside the selected city: customers only see cars of their own city.',
    _ => key,
  };
}

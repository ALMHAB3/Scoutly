import '../../../models/partner_dashboard_model.dart';

/// What a partner fills in about a listing besides its common fields: the
/// attributes of each type, their rules and how they are written as text.

enum AttributeKind { text, number, list, yesNo, choice }

enum ListingFieldProblem { missing, invalid }

/// The attributes of a new listing with their usual values.
Map<String, dynamic> starterAttributes(String type) => switch (type) {
      'flight' => {
          'duration_minutes': 120,
          'seat_class': 'Economy',
          'business_price': null,
          'first_price': null,
        },
      'hotel' => {
          'tax_and_fees_percentage': 12,
          'available_rooms': 15,
        },
      'car' => {
          'brand': '',
          'model': '',
          'category': 'economy',
          'year': DateTime.now().year,
          'pickup_address': '',
          'seats': 4,
          'doors': 4,
          'luggage_capacity': 2,
          'transmission': 'automatic',
          'fuel_type': 'gasoline',
          'engine': '',
          'fuel_economy': '',
          'color': '',
          'rating': 0,
          'insurance_fee': 4,
          'service_fee': 10,
          'available_vehicles': 1,
          'has_ac': true,
          'has_gps': false,
          'has_bluetooth': false,
        },
      'transfer' => {
          'vehicle_type': 'sedan',
          'max_passengers': 4,
          'max_luggage': 2,
          'duration_minutes': 60,
          'included_services': <String>[],
        },
      'package' => {
          'duration_nights': 3,
          'category': 'city',
          'highlights': <String>[],
        },
      _ => const {},
    };

/// The attributes with a field of their own in the form, in its order.
List<String> listingAttributes(String type) =>
    [...starterAttributes(type).keys];

/// The values the app filters cars on: free text would hide a car.
const attributeChoices = {
  'category': ['economy', 'suv', 'luxury', 'electric', 'van'],
  'transmission': ['automatic', 'manual'],
  'fuel_type': ['gasoline', 'diesel', 'hybrid', 'electric'],
};

AttributeKind attributeKind(String type, String key) =>
    type == 'car' && attributeChoices.containsKey(key)
        ? AttributeKind.choice
        : _yesNo.contains(key)
            ? AttributeKind.yesNo
            : _lists.contains(key)
                ? AttributeKind.list
                : _wholeNumbers.contains(key) || _numbers.contains(key)
                    ? AttributeKind.number
                    : AttributeKind.text;

const _yesNo = {'has_ac', 'has_gps', 'has_bluetooth'};
const _lists = {'included_services', 'highlights'};
const _numbers = {
  'business_price',
  'first_price',
  'rating',
  'tax_and_fees_percentage',
  'duration_minutes',
  'insurance_fee',
  'service_fee',
};
const _wholeNumbers = {
  'available_rooms',
  'year',
  'seats',
  'max_passengers',
  'max_luggage',
  'luggage_capacity',
  'available_vehicles',
  'duration_nights',
  'doors',
};
const _required = {
  'available_rooms',
  'seat_class',
  'duration_minutes',
  'brand',
  'model',
  'category',
  'year',
  'seats',
  'transmission',
  'fuel_type',
  'vehicle_type',
  'duration_nights',
  'pickup_address',
};

/// Numbers that may stay empty.
const _optionalNumbers = {'business_price', 'first_price', 'doors'};

/// The smallest and largest number of an attribute.
(num, num) _limits(String key) => switch (key) {
      'rating' => (0, 5),
      'tax_and_fees_percentage' => (0, 100),
      'doors' => (2, 9),
      'seats' ||
      'max_passengers' ||
      'year' ||
      'duration_nights' ||
      'duration_minutes' =>
        (1, double.infinity),
      _ => (0, double.infinity),
    };

ListingFieldProblem? attributeProblem(String key, String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty && _required.contains(key)) {
    return ListingFieldProblem.missing;
  }
  final isWhole = _wholeNumbers.contains(key);
  if (!isWhole && !_numbers.contains(key)) return null;
  if (trimmed.isEmpty && _optionalNumbers.contains(key)) return null;
  final number = num.tryParse(trimmed);
  final (least, most) = _limits(key);
  return number == null ||
          !number.isFinite ||
          number < least ||
          number > most ||
          (isWhole && number != number.round())
      ? ListingFieldProblem.invalid
      : null;
}

/// The text of an attribute's field.
String writeAttributeValue(Object? value) => switch (value) {
      null => '',
      List<Object?> list => list.join(', '),
      _ => '$value',
    };

/// The value of an attribute's field without an [attributeProblem].
Object? parseAttribute(String key, String text) {
  final trimmed = text.trim();
  if (_lists.contains(key)) {
    return [
      for (final part in trimmed.split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ];
  }
  if (_wholeNumbers.contains(key)) return num.tryParse(trimmed)?.toInt();
  if (_numbers.contains(key)) return num.tryParse(trimmed);
  return trimmed;
}

// ---- On the partner's cards ----

/// The other attributes of a listing worth showing, with their names.
List<(String, String)> listingDetails(
  PartnerListing listing, {
  required String yes,
  required String no,
}) =>
    [
      for (final MapEntry(:key, :value) in listing.nonEmptyAttributes.entries)
        if (_isDetail(key.trim().toLowerCase()))
          if (attributeText(value, yes: yes, no: no) case final text?)
            (_readable(key), text),
    ].take(6).toList();

/// Null when there is nothing to show.
String? attributeText(Object? value,
    {required String yes, required String no}) {
  if (value == null || value is Map) return null;
  if (value is List) {
    final items = attributeList(value, yes: yes, no: no).take(3);
    return items.isEmpty ? null : items.join(', ');
  }
  if (value is double && !value.isFinite) return null;
  if (value is bool) return value ? yes : no;
  final text = '$value'.trim();
  if (const {'', 'null', 'undefined'}.contains(text.toLowerCase())) return null;
  return text.length > 80 ? '${text.substring(0, 77)}…' : text;
}

List<String> attributeList(Object? value,
        {required String yes, required String no}) =>
    [
      if (value is List)
        for (final item in value)
          if (attributeText(item, yes: yes, no: no) case final text?) text,
    ];

String _readable(String key) => key
    .replaceAllMapped(
        RegExp(r'([a-z])([A-Z])'), (match) => '${match[1]} ${match[2]}')
    .split(RegExp(r'[_\-\s]+'))
    .where((part) => part.isNotEmpty)
    .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
    .join(' ');

bool _isDetail(String key) =>
    key.isNotEmpty &&
    !_shownElsewhere.contains(key) &&
    !key.endsWith('_id') &&
    !_privateParts.any(key.contains);

const _privateParts = [
  'password',
  'token',
  'secret',
  'credential',
  'private',
  'internal',
  'contact',
  'email',
  'phone',
  'photo',
  'image',
  'url',
  'path',
];

const _shownElsewhere = {
  'listing_code',
  'flight_number',
  'address',
  'location_name',
  'neighborhood',
  'district',
  'landmark',
  'location_input',
  'amenities',
  'available_rooms',
  'available_vehicles',
  'stars',
  'room_types',
  'gallery_images',
  'google_maps_url',
  'google_place_id',
  'place_id',
  'google_rating',
  'google_review_count',
  'latitude',
  'longitude',
  'tax_and_fees_percentage',
  'rating',
  'fuel_type',
  'transmission',
  'has_ac',
  'luggage_capacity',
  'seats',
  'features',
};

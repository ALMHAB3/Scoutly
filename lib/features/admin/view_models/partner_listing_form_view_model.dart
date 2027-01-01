import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/api_result.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/flight_model.dart';
import '../../../models/libyan_cities.dart';
import '../../../models/partner_dashboard_model.dart';
import '../../aircraft/aircraft.dart';
import '../../aircraft/aircraft_catalog.dart';
import '../data/partner_repository.dart';
import 'hotel_location_parser.dart';
import 'listing_attributes.dart';

/// A photo chosen on the device, uploaded when the listing is finished.
typedef ListingPhoto = ({String filename, Uint8List bytes});

/// The written fields every type shares, or that have rules of their own; the
/// others are attributes. An airport is written as "Tripoli [MJI]".
enum ListingField {
  title,
  description,
  imageUrl,
  price,
  city,
  country,

  /// The map link of a hotel, or where a car is waiting.
  location,
  locationName,
  origin,
  destination,
  departure,
  arrival,
  pickupCity,
  dropoffCity,
  pickupTime,
}

/// Why a listing whose fields are right cannot be finished.
/// [refused]: a photo was not accepted, see `serverError`.
enum ListingProblem {
  price,
  country,
  hotelPhoto,
  carPhoto,
  flightTimes,
  pickupOutsideCity,
  aircraftHasBookings,
  location,
  refused,
}

/// Fills one listing of a partner company.
class PartnerListingFormViewModel extends ViewModel {
  PartnerListingFormViewModel({
    required this.type,
    this.existing,
    PartnerRepository partner = const PartnerRepository(),
    Future<LatLng> Function() locate = _currentLocation,
    Future<ListingPhoto?> Function() pickPhoto = _onePhoto,
    Future<List<ListingPhoto>> Function() pickPhotos = _morePhotos,
    Duration searchDelay = const Duration(milliseconds: 350),
  })  : _partner = partner,
        _locate = locate,
        _pickPhoto = pickPhoto,
        _pickPhotos = pickPhotos,
        _searchDelay = searchDelay {
    final known = existing?.attributes ?? const {};
    for (final MapEntry(:key, :value) in starterAttributes(type).entries) {
      final start = known.containsKey(key) ? known[key] : value;
      switch (attributeKind(type, key)) {
        case AttributeKind.yesNo:
          _switches[key] = start == true;
        case AttributeKind.choice:
          // Old listings may hold free text.
          final choices = attributeChoices[key]!;
          final written = writeAttributeValue(start).trim().toLowerCase();
          _attributes[key] =
              choices.contains(written) ? written : choices.first;
        case _:
          _attributes[key] = writeAttributeValue(start);
      }
    }
    if (known[_tagsKey] case final List<Object?> tags) {
      _tags.addAll(tags.map((tag) => '$tag'));
    }
    if (known['gallery_images'] case final List<Object?> photos) {
      _gallery.addAll(photos.map((photo) => '$photo'));
    }
    final originCity = '${known['origin_city'] ?? existing?.city ?? ''}';
    final destinationCity = '${known['destination_city'] ?? //
        known['destination'] ?? _destinationIn(existing?.title ?? '')}';
    _texts = {
      ListingField.title: existing?.title ?? '',
      ListingField.description: existing?.description ?? '',
      ListingField.imageUrl: existing?.imageUrl ?? '',
      ListingField.price: existing == null ? '' : '${existing!.price}',
      ListingField.city: existing?.city ?? '',
      ListingField.country: existing?.country ?? '',
      ListingField.location: _oldPlace ??
          (known['latitude'] != null && known['longitude'] != null
              ? '${known['latitude']},${known['longitude']}'
              : ''),
      ListingField.locationName:
          '${known['location_name'] ?? existing?.locationName ?? ''}',
      ListingField.origin: _airportText(originCity, known['origin_code']),
      ListingField.destination:
          _airportText(destinationCity, known['destination_code']),
      ListingField.departure: _timeText(known['departure_time']),
      ListingField.arrival: _timeText(known['arrival_time']),
      ListingField.pickupCity: '${known['pickup_location'] ?? ''}',
      ListingField.dropoffCity: '${known['dropoff_location'] ?? ''}',
      ListingField.pickupTime: _timeText(known['pickup_time']),
    };
  }

  /// Shown full width at most; a camera's original is several megabytes.
  static const double _photoSide = 1920;

  static Future<ListingPhoto?> _onePhoto() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: _photoSide,
      maxHeight: _photoSide,
      imageQuality: 85,
    );
    return photo == null ? null : _read(photo);
  }

  static Future<List<ListingPhoto>> _morePhotos() async =>
      Future.wait((await ImagePicker().pickMultiImage(
        maxWidth: _photoSide,
        maxHeight: _photoSide,
        imageQuality: 85,
      ))
          .map(_read));

  static Future<ListingPhoto> _read(XFile photo) async =>
      (filename: photo.name, bytes: await photo.readAsBytes());

  static Future<LatLng> _currentLocation() async {
    final position = await const CurrentLocationService().getPosition();
    return LatLng(position.latitude, position.longitude);
  }

  /// 'flight', 'hotel', 'car', 'transfer' or 'package'.
  final String type;
  final PartnerListing? existing;
  final PartnerRepository _partner;
  final Future<LatLng> Function() _locate;
  final Future<ListingPhoto?> Function() _pickPhoto;
  final Future<List<ListingPhoto>> Function() _pickPhotos;
  final Duration _searchDelay;

  bool get isNew => existing == null;

  void _change(void Function() change) {
    change();
    notifyListeners();
  }

  // ---- Fields ----

  late final Map<ListingField, String> _texts;

  String text(ListingField field) => _texts[field]!;
  String _trimmed(ListingField field) => text(field).trim();

  void write(ListingField field, String text) => _change(() {
        _texts[field] = text;
        final place = _givesCountry.contains(field) ? _cityIn(text) : null;
        if (place != null) _texts[ListingField.country] = place.country;
      });

  static const _givesCountry = {ListingField.city, ListingField.pickupCity};

  /// A place chosen from the list instead of written.
  void choose(ListingField field, AirportOption airport) => _change(() {
        _texts[field] =
            _airports.contains(field) ? airport.label : airport.city;
        if (field == ListingField.origin || _givesCountry.contains(field)) {
          _texts[ListingField.country] = airport.country;
        }
        _problem = null;
      });

  /// The city of a car, chosen from the list instead of written.
  void chooseCity(LibyanCity city) {
    write(ListingField.city, city.name);
    _change(() => _problem = null);
  }

  static const _airports = {ListingField.origin, ListingField.destination};

  int _searches = 0;

  /// Airports for what is being written; none once more is written.
  Future<Iterable<AirportOption>> airports(String written) async {
    final search = ++_searches;
    final query = written.trim();
    Iterable<AirportOption> known() =>
        AirportOption.supported.where((airport) => airport.matches(query));
    if (query.length < 2) return known();
    await Future<void>.delayed(_searchDelay);
    if (search != _searches || isDisposed) return const [];
    try {
      return await _partner.airports(query);
    } catch (_) {
      return known();
    }
  }

  /// The cities a car can wait in, by what is being written.
  List<LibyanCity> cities(String written) =>
      written.trim().isEmpty ? libyanCities : libyanCitiesMatching(written);

  /// The city of a listing. A car can wait in any, the other services are
  /// offered where there is an airport.
  AirportOption? _cityIn(String text) {
    if (type != 'car') return AirportOption.byCity(text);
    final city = libyanCityNamed(text);
    if (city == null) return null;
    return AirportOption.byCity(city.name) ??
        AirportOption(
            code: '', city: city.name, airportName: '', country: 'Libya');
  }

  DateTime? time(ListingField field) => _timeIn(text(field));

  void setTime(ListingField field, DateTime time) => _change(() {
        _texts[field] = _timeText(time);
        _problem = null;
      });

  /// The fields that have to be right, by type.
  Iterable<ListingField> get _checked => [
        ListingField.title,
        ...switch (type) {
          'flight' => const [
              ListingField.origin,
              ListingField.destination,
              ListingField.departure,
              ListingField.arrival,
            ],
          'transfer' => const [
              ListingField.pickupCity,
              ListingField.dropoffCity,
              ListingField.pickupTime,
            ],
          'hotel' => const [
              ListingField.city,
              ListingField.locationName,
              ListingField.location,
              ListingField.country,
            ],
          'car' => const [ListingField.city, ListingField.location],
          _ => const [ListingField.city],
        },
      ];

  ListingFieldProblem? fieldProblem(ListingField field) {
    final isMissing = switch (field) {
      ListingField.title ||
      ListingField.locationName =>
        _trimmed(field).isEmpty,
      // The others take it from their city.
      ListingField.country => type == 'hotel' && _trimmed(field).isEmpty,
      ListingField.city ||
      ListingField.pickupCity ||
      ListingField.dropoffCity =>
        _cityIn(text(field)) == null,
      ListingField.origin ||
      ListingField.destination =>
        _airportIn(text(field)) == null,
      ListingField.departure ||
      ListingField.arrival ||
      ListingField.pickupTime =>
        time(field) == null,
      ListingField.location =>
        type == 'car' ? pin == null : _trimmed(field).isEmpty,
      _ => false,
    };
    if (isMissing) return ListingFieldProblem.missing;
    return field == ListingField.location && _place == null
        ? ListingFieldProblem.invalid
        : null;
  }

  // ---- Attributes ----

  final _attributes = <String, String>{};
  final _switches = <String, bool>{};

  String attribute(String key) => _attributes[key]!;
  void writeAttribute(String key, String text) =>
      _change(() => _attributes[key] = text);

  bool isOn(String key) => _switches[key]!;
  void turn(String key, bool on) => _change(() => _switches[key] = on);

  ListingFieldProblem? problemOf(String key) =>
      attributeProblem(key, attribute(key));

  /// The amenities of a hotel or the features of a car.
  List<String> get tags => List.unmodifiable(_tags);
  final _tags = <String>[];

  String get _tagsKey => type == 'car' ? 'features' : 'amenities';

  /// Several at once, separated by commas; each is kept once.
  void addTags(String written) => _change(() {
        for (final tag in written.split(',').map((part) => part.trim())) {
          final isKnown =
              _tags.any((known) => known.toLowerCase() == tag.toLowerCase());
          if (tag.isNotEmpty && !isKnown) _tags.add(tag);
        }
      });

  void removeTag(String tag) => _change(() => _tags.remove(tag));

  // ---- Aircraft ----

  Aircraft get aircraft => _aircraft;
  late Aircraft _aircraft = _oldAircraft;
  set aircraftId(String id) => _change(() => _aircraft = aircraftFor(id));

  Aircraft get _oldAircraft => aircraftFor(
        existing?.attributes['aircraft_model']?.toString(),
        seatLayout: '${existing?.attributes['seat_layout'] ?? ''}',
      );

  // ---- Place on the map ----

  /// What the location says, or null when it says nothing.
  Map<String, dynamic>? get _place {
    try {
      return parseHotelLocationInput(text(ListingField.location));
    } on FormatException {
      return null;
    }
  }

  /// What the place was before, as the partner wrote it.
  String? get _oldPlace {
    final known = existing?.attributes ?? const {};
    final place = known['google_maps_url'] ??
        known['location_input'] ??
        known['place_id'] ??
        known['google_place_id'];
    return place?.toString();
  }

  LatLng? get pin => switch (_place) {
        {'latitude': final num latitude, 'longitude': final num longitude} =>
          LatLng(latitude.toDouble(), longitude.toDouble()),
        _ => null,
      };

  set pin(LatLng? point) => write(
      ListingField.location,
      point == null
          ? ''
          : '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}');

  /// Where the map opens: the car, its city, or Tripoli.
  LatLng get mapStart {
    final city = libyanCityNamed(text(ListingField.city)) ?? libyanCities.first;
    return pin ?? LatLng(city.latitude, city.longitude);
  }

  /// Puts the car where the partner is standing.
  Future<void> locate() async {
    try {
      final here = await _locate();
      pin = here;
    } on CurrentLocationException {
      _change(() => _problem = ListingProblem.location);
    }
  }

  // ---- Photos ----

  /// The photo the listing has already; empty without one.
  String get oldPhoto => _trimmed(ListingField.imageUrl);

  /// The one that replaces it.
  ListingPhoto? get newPhoto => _newPhoto;
  ListingPhoto? _newPhoto;

  bool get hasPhoto => _newPhoto != null || oldPhoto.isNotEmpty;

  /// The addresses of a hotel's other photos, and the new ones.
  List<String> get gallery => List.unmodifiable(_gallery);
  final _gallery = <String>[];
  List<ListingPhoto> get newGallery => List.unmodifiable(_newGallery);
  final _newGallery = <ListingPhoto>[];

  Future<void> chooseMainPhoto() async {
    final photo = await _pickPhoto();
    if (photo != null) _change(() => _newPhoto = photo);
  }

  Future<void> addPhotos() async {
    final photos = await _pickPhotos();
    _change(() => _newGallery.addAll(photos));
  }

  void removePhoto(int index) => _change(() => _gallery.removeAt(index));
  void removeNewPhoto(int index) => _change(() => _newGallery.removeAt(index));

  // ---- Finishing ----

  bool get isSaving => _saving;
  bool _saving = false;

  ListingProblem? get problem => _problem;
  ListingProblem? _problem;

  /// Why the server refused a photo, when it said so.
  String? get serverError => _serverError;
  String? _serverError;

  /// The finished listing with its photos uploaded; null while something is
  /// wrong, see [fieldProblem], [problemOf] and [problem].
  Future<PartnerListing?> build() async {
    final isWrong = _checked.any((field) => fieldProblem(field) != null) ||
        _attributes.keys.any((key) => problemOf(key) != null);
    if (_saving || isWrong) return null;
    _problem = _check();
    _saving = _problem == null;
    notifyListeners();
    if (!_saving) return null;
    final listing = await _build();
    _change(() => _saving = false);
    return isDisposed ? null : listing;
  }

  double? get _price {
    final price = double.tryParse(_trimmed(ListingField.price));
    return price != null && price.isFinite && price >= 0 ? price : null;
  }

  ListingProblem? _check() {
    if (_price == null) return ListingProblem.price;
    return switch (type) {
      'hotel' when _trimmed(ListingField.country).length > 255 =>
        ListingProblem.country,
      'hotel' when !hasPhoto => ListingProblem.hotelPhoto,
      'car' when !hasPhoto => ListingProblem.carPhoto,
      'car' when !_isInItsCity => ListingProblem.pickupOutsideCity,
      'flight'
          when !time(ListingField.arrival)!
              .isAfter(time(ListingField.departure)!) =>
        ListingProblem.flightTimes,
      'flight' when !isNew && _isNewAircraft && _hasBookings =>
        ListingProblem.aircraftHasBookings,
      _ => null,
    };
  }

  /// Customers see the cars of the city they are in only. A city with an
  /// airport also stands for the small ones around it.
  bool get _isInItsCity {
    final city = _cityIn(text(ListingField.city))!.city;
    final LatLng(:latitude, :longitude) = pin!;
    return libyanCityNear(latitude, longitude)?.name == city ||
        AirportOption.nearestTo(latitude, longitude)?.city == city;
  }

  bool get _isNewAircraft => _oldAircraft.id != _aircraft.id;
  bool get _hasBookings => _freeSeats < _oldAircraft.seatCapacity;
  int get _freeSeats =>
      int.tryParse('${existing?.attributes['seats_available']}') ??
      _aircraft.seatCapacity;

  Future<PartnerListing?> _build() async {
    final place = switch (type) {
      'flight' => _airportIn(text(ListingField.origin)),
      'transfer' => _cityIn(text(ListingField.pickupCity)),
      _ => _cityIn(text(ListingField.city)),
    }!;
    final attributes = <String, dynamic>{
      ...?existing?.attributes,
      for (final MapEntry(:key, :value) in _attributes.entries)
        key: parseAttribute(key, value),
      ..._switches,
    }..removeWhere((key, _) => _writtenByServer.contains(key));
    switch (type) {
      case 'hotel':
        _describeHotel(attributes);
      case 'car':
        _describeCar(attributes);
      case 'flight':
        _describeFlight(attributes);
      case 'transfer':
        attributes.addAll({
          'pickup_location': _trimmed(ListingField.pickupCity),
          'dropoff_location': _trimmed(ListingField.dropoffCity),
          'pickup_time': time(ListingField.pickupTime)!.toIso8601String(),
        });
    }
    attributes['location_code'] = place.code;
    attributes['location_region'] = place.region;

    var imageUrl = type == 'flight' ? '' : oldPhoto;
    if (_newPhoto case final photo?) {
      final address = await _upload(photo);
      if (address == null) return null;
      imageUrl = address;
    }
    if (type == 'hotel') {
      final gallery = [
        if (_newPhoto != null &&
            oldPhoto.isNotEmpty &&
            !_gallery.contains(oldPhoto))
          oldPhoto,
        ..._gallery,
      ];
      for (final photo in _newGallery) {
        final address = await _upload(photo);
        if (address == null) return null;
        gallery.add(address);
      }
      attributes['gallery_images'] = gallery;
    }

    return PartnerListing(
      id: existing?.id,
      type: type,
      title: _trimmed(ListingField.title),
      city: place.city,
      country: type == 'hotel' ? _trimmed(ListingField.country) : place.country,
      description: type == 'flight' ? '' : _trimmed(ListingField.description),
      imageUrl: imageUrl,
      price: _price!,
      active: existing?.active ?? true,
      attributes: attributes,
    );
  }

  /// The photo's address; null when it was refused or the form was closed.
  Future<String?> _upload(ListingPhoto photo) async {
    if (isDisposed) return null;
    final ApiResult<String> result = await (type == 'car'
        ? _partner.uploadCarPhoto(bytes: photo.bytes, filename: photo.filename)
        : _partner.uploadHotelPhoto(
            bytes: photo.bytes, filename: photo.filename));
    if (result.data == null) {
      _problem = ListingProblem.refused;
      _serverError = result.errorMessage;
    }
    return result.data;
  }

  void _describeHotel(Map<String, dynamic> attributes) {
    final written = _trimmed(ListingField.location);
    final place = _place!;
    final placeId = place['google_place_id'];
    if (written != (_oldPlace ?? '').trim()) {
      if (!place.containsKey('latitude')) {
        attributes
          ..remove('latitude')
          ..remove('longitude');
      }
      if (placeId == null) {
        attributes
          ..remove('google_place_id')
          ..remove('place_id');
      }
    }
    attributes
      ..addAll(place)
      ..['location_name'] = _trimmed(ListingField.locationName)
      ..['amenities'] = tags
      ..['google_maps_url'] = written
      ..removeWhere((key, _) => _ratings.contains(key));
    if (placeId != null) attributes['place_id'] = placeId;
  }

  void _describeCar(Map<String, dynamic> attributes) {
    attributes
      ..['features'] = tags
      ..['latitude'] = pin!.latitude
      ..['longitude'] = pin!.longitude
      ..['google_maps_url'] = _trimmed(ListingField.location)
      ..removeWhere((key, value) =>
          const {'engine', 'fuel_economy', 'color', 'doors'}.contains(key) &&
          (value == null || value == ''));
  }

  void _describeFlight(Map<String, dynamic> attributes) {
    final origin = _airportIn(text(ListingField.origin))!;
    final destination = _airportIn(text(ListingField.destination))!;
    attributes.addAll({
      'origin_city': origin.city,
      'origin_code': origin.code,
      'origin_country': origin.country,
      'origin_region': origin.region,
      'destination_city': destination.city,
      'destination_code': destination.code,
      'destination_country': destination.country,
      'destination_region': destination.region,
      'departure_time': time(ListingField.departure)!.toIso8601String(),
      'arrival_time': time(ListingField.arrival)!.toIso8601String(),
      'aircraft_model': _aircraft.id,
      'aircraft_name': _aircraft.name,
      'seat_layout': _aircraft.seatLayout,
      'seat_rows': _aircraft.rowCount,
      'row_count': _aircraft.rowCount,
      'seat_capacity': _aircraft.seatCapacity,
      'seats_available':
          isNew || _isNewAircraft ? _aircraft.seatCapacity : _freeSeats,
    });
  }

  /// Google's own numbers: the server reads them itself.
  static const _ratings = {
    'google_rating',
    'google_review_count',
    'rating',
    'review_count',
    'stars',
  };

  static const _writtenByServer = {
    'listing_code',
    'flight_number',
    'airline_code',
    'status',
    'is_active',
    'aircraft_model',
    'aircraft_name',
    'seat_layout',
    'seat_rows',
    'row_count',
    'seat_capacity',
    'seats_available',
    'is_direct',
    'stops',
  };

  // ---- Texts of airports and times ----

  static String _airportText(String city, Object? code) {
    final known = code ?? AirportOption.byCity(city)?.code ?? '';
    return city.isEmpty || known == '' ? city : '$city [$known]';
  }

  /// The airport "Tripoli [MJI]", or the first one of "Tripoli".
  static AirportOption? _airportIn(String text) {
    final match =
        RegExp(r'^(.*?)\s*\[([A-Za-z]{3})\]$').firstMatch(text.trim());
    if (match == null) return AirportOption.byCity(text);
    final airport = AirportOption.byCode(match[2]!);
    return airport?.city.toLowerCase() == match[1]!.trim().toLowerCase()
        ? airport
        : null;
  }

  /// "Tripoli to Tunis": the title of a flight without a destination.
  static String _destinationIn(String title) {
    final separator = title.toLowerCase().indexOf(' to ');
    return separator < 0 ? '' : title.substring(separator + 4).trim();
  }

  static DateTime? _timeIn(Object? text) =>
      DateTime.tryParse('$text'.trim().replaceFirst(' ', 'T'));

  static String _timeText(Object? time) {
    final known = time is DateTime ? time : _timeIn(time);
    return known == null ? '' : DateFormat('yyyy-MM-dd HH:mm').format(known);
  }
}

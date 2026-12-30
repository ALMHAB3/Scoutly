import 'dart:async';

import '../../../core/booking/booking_desk.dart';
import '../../../core/mvvm/view_model.dart';
import '../../../core/services/current_location_service.dart';
import '../../../models/flight_model.dart';
import '../../../models/hotel_destination_suggestion.dart';
import '../../../models/hotel_search.dart';
import '../data/hotels_repository.dart';
import 'hotel_destinations_view_model.dart';
import 'hotel_results_view_model.dart';

/// Where, when and for whom a hotel is wanted.
class HotelSearchViewModel extends ViewModel {
  HotelSearchViewModel({
    String? city,
    HotelsRepository hotels = const HotelsRepository(),
    HotelResultsViewModel? results,
    DateTime Function() now = DateTime.now,
  })  : _hotels = hotels,
        _now = now,
        _text = city?.trim() ?? '',
        destinations = HotelDestinationsViewModel(hotels: hotels),
        results = results ?? HotelResultsViewModel(hotels: hotels) {
    final today = bookable.first;
    setDates(_daysAfter(today, 7), _daysAfter(today, 10));
    follow(destinations);
    follow(this.results);
  }

  static const mostRooms = 10, mostGuests = 20;

  /// The server takes stays up to this many days ahead.
  static const _bookableDays = 330;

  final HotelsRepository _hotels;
  final DateTime Function() _now;

  final HotelDestinationsViewModel destinations;
  final HotelResultsViewModel results;

  /// What the field of the place shows.
  String get text => _text;
  String _text;

  /// The place chosen from the list.
  HotelDestinationSuggestion? get destination => _destination;
  HotelDestinationSuggestion? _destination;

  /// The customer searched without choosing a place.
  bool get needsDestination => _needsDestination;
  bool _needsDestination = false;

  bool get isLocating => _locating;
  bool _locating = false;

  CurrentLocationError? get locationError => _locationError;
  CurrentLocationError? _locationError;

  DateTime get checkIn => _checkIn;
  late DateTime _checkIn;

  DateTime get checkOut => _checkOut;
  late DateTime _checkOut;

  int get nights => nightsBetween(_checkIn, _checkOut);

  int get rooms => _rooms;
  int _rooms = 1;

  int get guests => _guests;
  int _guests = 2;

  bool get isSearching => results.isLoading && !_locating;
  bool get isBusy => results.isLoading || _locating;

  /// The first and the last day of the calendar.
  ({DateTime first, DateTime last}) get bookable {
    final today = _dateOnly(_now());
    return (first: today, last: _daysAfter(today, _bookableDays));
  }

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static DateTime _daysAfter(DateTime date, int days) =>
      DateTime(date.year, date.month, date.day + days);

  /// Moves days that cannot be booked to the closest ones that can.
  void setDates(DateTime checkIn, DateTime checkOut) {
    final (:first, :last) = bookable;
    var from = _dateOnly(checkIn), to = _dateOnly(checkOut);
    if (from.isBefore(first)) from = first;
    if (!from.isBefore(last)) from = _daysAfter(last, -1);
    if (to.isAfter(last)) to = last;
    if (!to.isAfter(from)) to = _daysAfter(from, 1);
    _checkIn = from;
    _checkOut = to;
    notifyListeners();
  }

  /// Every room has a guest.
  void setRooms(int rooms) {
    _rooms = rooms;
    if (_guests < rooms) _guests = rooms;
    notifyListeners();
  }

  void setGuests(int guests) {
    _guests = guests;
    notifyListeners();
  }

  void type(String text, {required String language}) {
    _text = text;
    _destination = null;
    _forgetProblems();
    destinations.type(text, language: language);
  }

  void choose(HotelDestinationSuggestion place, {required String language}) {
    _destination = place;
    _text = place.displayName(language);
    _forgetProblems();
    destinations.clear();
  }

  void _forgetProblems() {
    _needsDestination = false;
    _locationError = null;
  }

  /// Offers places for the typed text without waiting.
  Future<void> suggest({required String language}) async {
    if (_destination != null || _text.trim().length < 2) return;
    await destinations.ask(_text, language: language);
  }

  HotelSearchParams _params(String city, [HotelDestinationSuggestion? place]) =>
      HotelSearchParams(
        city: city,
        destinationCode: place?.destinationCode,
        countryCode: place?.countryCode,
        placeId: place?.placeId,
        latitude: place?.latitude,
        longitude: place?.longitude,
        checkIn: _checkIn,
        checkOut: _checkOut,
        rooms: _rooms,
        guests: _guests,
      );

  /// Whether the results can be shown. [waiting] covers the page while the
  /// hotels of a city are read.
  Future<bool> search({
    required String language,
    BookingSaver Function(String city)? waiting,
  }) async {
    final place = _destination;
    if (place == null) {
      await suggest(language: language);
      _needsDestination = true;
      notifyListeners();
      return false;
    }
    _forgetProblems();
    final city = place.displayName(language);
    await _cover(
        waiting?.call(city), () => results.search(_params(place.name, place)));
    unawaited(_hotels.rememberCity(city));
    return true;
  }

  /// Searches around the customer. A place without a name is called
  /// [unknownPlace].
  Future<bool> searchNearby({
    required String language,
    required String unknownPlace,
    BookingSaver Function(String city)? waiting,
  }) async {
    _locating = true;
    _forgetProblems();
    notifyListeners();
    try {
      final here = await _hotels.currentPlace();
      if (isDisposed) return false;
      final (latitude, longitude) =
          (here.position.latitude, here.position.longitude);
      final city = AirportOption.byCity(here.city ?? '')?.city ??
          AirportOption.nearestTo(latitude, longitude)?.city ??
          here.city ??
          unknownPlace;
      choose(
        HotelDestinationSuggestion(
          name: city,
          localizedName: here.city,
          countryName: here.country,
          latitude: latitude,
          longitude: longitude,
        ),
        language: language,
      );
      await _cover(
        waiting?.call(city),
        () => results.searchNearby(_params(city),
            latitude: latitude, longitude: longitude),
      );
      return true;
    } on CurrentLocationException catch (error) {
      _locationError = error.reason;
      return false;
    } finally {
      _locating = false;
      notifyListeners();
    }
  }

  Future<void> _cover(BookingSaver? waiting, Future<void> Function() work) =>
      waiting == null ? work() : waiting(work);

  @override
  void dispose() {
    super.dispose();
    destinations.dispose();
    results.dispose();
  }
}

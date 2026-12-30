import '../../../core/mvvm/view_model.dart';
import '../../flight_booking/data/flight_search_history.dart';
import '../../hotel_booking/data/hotel_search_history.dart';

typedef FlightDestination = ({String code, String city});

/// Offers the last search again before a new one is typed.
class LastSearchViewModel<T extends Object> extends ViewModel {
  LastSearchViewModel(this._read);

  static LastSearchViewModel<FlightDestination> flight() =>
      LastSearchViewModel(FlightSearchHistory.lastDestination);

  /// The name of a city.
  static LastSearchViewModel<String> hotel() =>
      LastSearchViewModel(HotelSearchHistory.lastCity);

  final Future<T?> Function() _read;

  bool get isLoading => _loading;
  bool _loading = true;

  T? get last => _last;
  T? _last;

  Future<void> load() async {
    _last = await _read();
    _loading = false;
    notifyListeners();
  }
}

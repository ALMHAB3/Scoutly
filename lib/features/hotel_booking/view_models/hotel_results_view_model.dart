import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/mvvm/view_model.dart';
import '../../../core/services/price_comparison.dart';
import '../../../models/hotel_model.dart';
import '../../../models/hotel_search.dart';
import '../data/hotels_repository.dart';

/// The hotels found for a stay, filtered by price and sorted.
///
/// The search page owns it, so that going back keeps the hotels, and hands it
/// to the results page as the argument of the route.
class HotelResultsViewModel extends ViewModel {
  HotelResultsViewModel({
    HotelsRepository hotels = const HotelsRepository(),
    PriceComparison? comparison,
  })  : _repository = hotels,
        comparison = comparison ?? PriceComparison.forProfile() {
    _currency = this.comparison.currency;
    this.comparison.addListener(_onPricesChanged);
  }

  static const _filterPause = Duration(milliseconds: 250);

  final HotelsRepository _repository;

  /// Compares prices in the currency of the customer.
  final PriceComparison comparison;

  /// Null until the first search.
  HotelSearchParams? get params => _params;
  HotelSearchParams? _params;

  List<HotelModel> get hotels => _shown;
  List<HotelModel> _shown = const [];
  List<HotelModel> _found = const [];

  bool get isLoading => _loading;
  bool _loading = false;

  bool get hasFailed => _failed;
  bool _failed = false;

  /// What the server says about the last search.
  List<String> get warnings => _warnings;
  List<String> _warnings = const [];

  HotelSort get sort => _sort;
  HotelSort _sort = HotelSort.rating;

  HotelFilter get filter => _filter;
  HotelFilter _filter = HotelFilter.all;

  late String _currency;
  int _search = 0;
  Timer? _pause;
  bool _nearby = false;

  /// Asks for the hotels of the last search.
  Future<HotelAnswer> Function()? _ask;

  /// Whether the server already left out the other prices.
  bool _filteredByServer = false;

  Future<void> search(HotelSearchParams params) {
    _params = params;
    _nearby = false;
    _found = _shown = const [];
    return _run(() {
      final (min, max) = _priceRange;
      return _repository.search(
        params,
        currency: comparison.currency,
        priceMin: min,
        priceMax: max,
      );
    });
  }

  /// Hotels around a position, the closest first.
  Future<void> searchNearby(
    HotelSearchParams params, {
    required double latitude,
    required double longitude,
  }) {
    _params = params;
    _nearby = true;
    _sort = HotelSort.distance;
    return _run(() async => (
          hotels: await _repository.near(latitude, longitude),
          warnings: const <String>[],
          failed: false,
        ));
  }

  /// Searches the same city again.
  Future<void> retry() async {
    if (_params case final params?) await search(params);
  }

  /// Repeats the last search after a pull, in a city or nearby. The present
  /// hotels stay until the answer, and also without one; false when there was
  /// none.
  Future<bool> refresh() async {
    final ask = _ask;
    if (ask == null || _loading) return true;
    final search = ++_search;
    unawaited(comparison.refresh());
    final answer = await _answerOf(ask);
    if (search != _search || isDisposed) return true;
    if (answer == null || answer.failed) return false;
    _take(answer);
    return true;
  }

  Future<void> _run(Future<HotelAnswer> Function() ask) async {
    _ask = ask;
    final search = ++_search;
    _filteredByServer = false;
    _loading = true;
    _failed = false;
    _warnings = const [];
    notifyListeners();
    unawaited(comparison.refresh());
    final answer = await _answerOf(ask);
    if (search != _search || isDisposed) return;
    _loading = false;
    _take(answer);
  }

  /// Null without an answer.
  static Future<HotelAnswer?> _answerOf(
      Future<HotelAnswer> Function() ask) async {
    try {
      return await ask();
    } catch (error) {
      debugPrint('Hotels could not be read: $error');
      return null;
    }
  }

  void _take(HotelAnswer? answer) {
    _found = answer?.hotels ?? const [];
    _warnings = answer?.warnings ?? const [];
    _failed = answer?.failed ?? true;
    _filteredByServer = answer != null && !_nearby;
    _arrange();
    notifyListeners();
  }

  void setSort(HotelSort sort) {
    _sort = sort;
    _arrange();
    notifyListeners();
  }

  void setFilter(HotelFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    _refilter();
    notifyListeners();
  }

  void _onPricesChanged() {
    final changed = _currency != comparison.currency;
    _currency = comparison.currency;
    if (changed && _filter != HotelFilter.all) {
      _refilter();
    } else {
      _arrange();
    }
    notifyListeners();
  }

  /// Filters the hotels that are there; soon the server looks for more.
  void _refilter() {
    _filteredByServer = false;
    _arrange();
    if (_nearby || _params == null) return;
    _pause?.cancel();
    _pause = Timer(_filterPause, retry);
  }

  /// Bounds in the chosen currency, as the server reads them.
  (double?, double?) get _priceRange => switch (_filter) {
        HotelFilter.budget => (null, 99.999999),
        HotelFilter.midRange => (100, 249.999999),
        HotelFilter.luxury => (250, null),
        HotelFilter.all => (null, null),
      };

  double? _priceOf(HotelModel hotel) {
    final price = hotel.comparisonNightlyPrice;
    return price == null
        ? null
        : comparison.convert(price, hotel.priceCurrencyCode);
  }

  bool _isInRange(HotelModel hotel) {
    if (_filter == HotelFilter.all || _filteredByServer) return true;
    final price = _priceOf(hotel);
    if (price == null) return false;
    final (min, max) = _priceRange;
    return (min == null || price >= min) && (max == null || price < max);
  }

  void _arrange() {
    int byPrice(HotelModel a, HotelModel b, {bool descending = false}) {
      final order =
          comparison.compare(_priceOf(a), _priceOf(b), descending: descending);
      return order != 0 ? order : a.id.compareTo(b.id);
    }

    _shown = _found.where(_isInRange).toList()
      ..sort(switch (_sort) {
        HotelSort.priceLow => byPrice,
        HotelSort.priceHigh => (a, b) => byPrice(a, b, descending: true),
        HotelSort.rating => (a, b) => b.rating.compareTo(a.rating),
        HotelSort.distance => (a, b) => (a.distanceMeters ?? double.infinity)
            .compareTo(b.distanceMeters ?? double.infinity),
      });
  }

  @override
  void dispose() {
    _pause?.cancel();
    comparison.removeListener(_onPricesChanged);
    comparison.dispose();
    super.dispose();
  }
}

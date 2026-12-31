import '../../../core/mvvm/view_model.dart';
import '../../../models/travel_package_model.dart';
import '../data/home_repository.dart';

/// All destinations, or the offers with the featured ones first.
enum PackagesListKind { ideas, deals }

class PackagesListArgs {
  const PackagesListArgs({required this.kind, this.packages = const []});

  final PackagesListKind kind;

  /// What the page before already has; the list is read when it is empty.
  final List<TravelPackage> packages;
}

/// All offers, by category.
class OffersViewModel extends ViewModel {
  OffersViewModel(PackagesListArgs args,
      {HomeRepository home = const HomeRepository()})
      : _home = home,
        _kind = args.kind,
        _offers = args.packages;

  static const allCategories = 'all';

  final HomeRepository _home;
  final PackagesListKind _kind;
  List<TravelPackage> _offers;

  bool get isDeals => _kind == PackagesListKind.deals;

  /// Nothing to show yet.
  bool get isLoading => _reading && _offers.isEmpty;
  bool _reading = false;

  bool get hasFailed => _failed;
  bool _failed = false;

  /// [allCategories], then those of the offers.
  List<String> get categories => [
        allCategories,
        ...{for (final offer in _offers) offer.category},
      ];

  String get category => _category;
  String _category = allCategories;
  set category(String value) {
    _category = value;
    notifyListeners();
  }

  List<TravelPackage> get visible {
    final shown = [
      ..._offers.where(
          (offer) => _category == allCategories || offer.category == _category),
    ];
    if (isDeals) shown.sort(TravelPackage.featuredThenCheaper);
    return shown;
  }

  /// Asks the server only when the page before had no offers.
  Future<void> load() async {
    if (_offers.isEmpty) await reload();
  }

  Future<void> reload() async {
    _reading = true;
    _failed = false;
    notifyListeners();
    await refresh();
  }

  /// Reads the offers again after a pull; the present ones stay without an
  /// answer. False when there was none.
  Future<bool> refresh() async {
    final result = await _home.offers();
    _offers = result.data ?? _offers;
    _failed = result.isFailure && _offers.isEmpty;
    _reading = false;
    if (!categories.contains(_category)) _category = allCategories;
    notifyListeners();
    return result.isSuccess;
  }
}

import '../../../core/mvvm/view_model.dart';
import '../../../models/announcement_model.dart';
import '../../../models/attraction_model.dart';
import '../../../models/travel_package_model.dart';
import '../../notifications/data/notifications_store.dart';
import '../data/home_repository.dart';

/// The sections of the home page: the board, the landmarks and the offers.
class HomeViewModel extends ViewModel {
  HomeViewModel({HomeRepository home = const HomeRepository()}) : _home = home;

  final HomeRepository _home;

  /// Featured offers first, then the cheaper ones.
  List<TravelPackage> get offers => _offers;
  List<TravelPackage> _offers = [];
  bool get isLoadingOffers => _loadingOffers;
  bool _loadingOffers = true;
  bool get offersFailed => _offersFailed;
  bool _offersFailed = false;

  List<AttractionModel> get monuments => _monuments;
  List<AttractionModel> _monuments = [];
  bool get isLoadingMonuments => _loadingMonuments;
  bool _loadingMonuments = true;
  bool get monumentsFailed => _monumentsFailed;
  bool _monumentsFailed = false;

  /// The board is extra: when it cannot be read, the page keeps what it had.
  List<Announcement> get announcements => _announcements;
  List<Announcement> _announcements = [];

  String pictureUrl(String address) => _home.pictureUrl(address);

  /// Reads the page. A part without an answer stays as it is; false when there
  /// was one.
  Future<bool> load() async {
    final parts = await Future.wait(
        [loadOffers(), loadMonuments(), _loadAnnouncements()]);
    return !parts.contains(false);
  }

  /// Reads the page again after a pull, and the notifications of its bell.
  Future<bool> refresh() async {
    final parts =
        await Future.wait([load(), NotificationsStore.instance.refresh()]);
    return !parts.contains(false);
  }

  Future<bool> loadOffers() async {
    final result = await _home.offers();
    if (result.data case final offers?) {
      _offers = [...offers]..sort(TravelPackage.featuredThenCheaper);
    }
    _offersFailed = result.isFailure && _offers.isEmpty;
    _loadingOffers = false;
    notifyListeners();
    return result.isSuccess;
  }

  Future<bool> loadMonuments() async {
    var answered = true;
    try {
      _monuments = await _home.monuments();
    } catch (_) {
      answered = false;
    }
    _monumentsFailed = !answered && _monuments.isEmpty;
    _loadingMonuments = false;
    notifyListeners();
    return answered;
  }

  Future<bool> _loadAnnouncements() async {
    final result = await _home.announcements();
    _announcements = result.data ?? _announcements;
    notifyListeners();
    return result.isSuccess;
  }

  /// The offer an announcement is about; null when it is gone.
  Future<TravelPackage?> offerOf(Announcement announcement) async {
    if (_offers.isEmpty) await loadOffers();
    return _offers
        .where((offer) => offer.id == announcement.offerId)
        .firstOrNull;
  }
}

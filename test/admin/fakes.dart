import 'package:image_picker/image_picker.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/admin/data/admin_catalog_repository.dart';
import 'package:scoutly/features/admin/data/admin_dashboard_repository.dart';
import 'package:scoutly/features/admin/data/admin_partners_repository.dart';
import 'package:scoutly/features/admin/data/announcements_repository.dart';
import 'package:scoutly/features/admin/data/exchange_rate_repository.dart';
import 'package:scoutly/models/admin_dashboard_model.dart';
import 'package:scoutly/models/announcement_model.dart';
import 'package:scoutly/models/attraction_model.dart';
import 'package:scoutly/models/flight_model.dart';
import 'package:scoutly/models/legacy_attraction_review_model.dart';
import 'package:scoutly/models/travel_package_model.dart';
import 'package:scoutly/models/user_model.dart';

UserModel user({String role = 'admin'}) =>
    UserModel.fromJson({'id': '1', 'name': 'Sara', 'role': role});

TravelPackage offer([Map<String, dynamic> json = const {}]) =>
    TravelPackage.fromJson({
      'id': 'tripoli',
      'title': 'Tripoli week',
      'location': 'Tripoli',
      'country': 'Libya',
      'description': 'A week',
      'hotel_price_per_night': 50,
      'duration_nights': 2,
      ...json,
    });

FlightModel flight({int id = 5, num price = 90}) => FlightModel.fromJson({
      'id': id,
      'partner_listing_id': id,
      'airline': 'Test Air',
      'economy_price': price,
    });

AdminCustomer customer(String name, String email) =>
    AdminCustomer.fromJson({'id': name, 'name': name, 'email': email});

AdminPartner partner(int id, String type) => AdminPartner.fromJson(
    {'id': id, 'name': 'P$id', 'service_type': type, 'status': 'active'});

class FakeDashboard implements AdminDashboardRepository {
  @override
  UserModel? user;

  ApiResult<AdminDashboardData> data = ApiResult.success(
      AdminDashboardData.fromJson({'summary': <String, dynamic>{}}));
  ApiResult<int> pending = ApiResult.success(4);
  ApiResult<AdminAttractionPopularity> places =
      ApiResult.success(AdminAttractionPopularity.fromJson(const {}));
  ApiResult<List<AdminReservation>> booked =
      ApiResult.success([AdminReservation.fromJson(const {})]);
  ApiResult<List<AdminCustomer>> people = ApiResult.success([
    customer('Mona', 'mona@example.com'),
    customer('Salem', 's@example.com'),
  ]);
  final calls = <String>[];

  @override
  Future<ApiResult<AdminDashboardData>> overview() async {
    calls.add('overview');
    return data;
  }

  @override
  Future<ApiResult<int>> pendingRequests() async {
    calls.add('pending');
    return pending;
  }

  @override
  Future<ApiResult<AdminAttractionPopularity>> popularity() async {
    calls.add('popularity');
    return places;
  }

  @override
  Future<ApiResult<List<AdminReservation>>> reservations() async {
    calls.add('reservations');
    return booked;
  }

  @override
  Future<ApiResult<List<AdminCustomer>>> customers() async {
    calls.add('customers');
    return people;
  }
}

class FakeCatalog implements AdminCatalogRepository {
  ApiResult<List<TravelPackage>> offerList = ApiResult.success([offer()]);
  ApiResult<List<FlightModel>> flightList = ApiResult.success([flight()]);
  ApiResult<List<AttractionModel>> monumentList = ApiResult.success(
      [AttractionModel.fromJson(const {'id': 'arch', 'name': 'Arch'})]);
  ApiResult<void> stored = ApiResult.success();
  final calls = <Object>[];

  Future<ApiResult<T>> _answer<T>(Object call, ApiResult<T> answer) async {
    calls.add(call);
    return answer;
  }

  @override
  Future<ApiResult<List<TravelPackage>>> offers() =>
      _answer('offers', offerList);

  @override
  Future<ApiResult<List<FlightModel>>> flights() =>
      _answer('flights', flightList);

  @override
  Future<ApiResult<void>> saveOffer(TravelPackage offer, {String? id}) =>
      _answer(('save', offer.title, id), stored);

  @override
  Future<ApiResult<void>> deleteOffer(String id) =>
      _answer(('delete', id), stored);

  @override
  Future<ApiResult<List<AttractionModel>>> monuments() =>
      _answer('monuments', monumentList);

  @override
  Future<ApiResult<void>> saveMonument(AttractionModel monument,
          {String? id}) =>
      _answer(('save', monument.name, id), stored);

  @override
  Future<ApiResult<void>> deleteMonument(String id) =>
      _answer(('delete', id), stored);

  @override
  Future<List<TravelPackage>> templates() async => [offer()];
}

class FakeAnnouncements implements AnnouncementsRepository {
  ApiResult<List<Announcement>> list = ApiResult.success(const []);
  ApiResult<void> stored = ApiResult.success();
  ApiResult<String> uploaded = ApiResult.success('/api/pictures/1');
  Announcement? saved;
  final calls = <Object>[];

  @override
  Future<ApiResult<List<Announcement>>> all() async {
    calls.add('all');
    return list;
  }

  @override
  Future<ApiResult<void>> save(Announcement announcement) async {
    saved = announcement;
    return stored;
  }

  @override
  Future<ApiResult<void>> delete(String id) async {
    calls.add(('delete', id));
    return stored;
  }

  @override
  Future<ApiResult<String>> uploadPicture(XFile picture) async {
    calls.add('upload');
    return uploaded;
  }

  @override
  String pictureUrl(String address) =>
      address.startsWith('/') ? 'https://server$address' : address;
}

class FakePartners implements AdminPartnersRepository {
  ApiResult<List<AdminPartner>> list = ApiResult.success([
    partner(1, 'hotel'),
    partner(2, 'attraction'),
  ]);
  ApiResult<List<LegacyAttractionPartner>> legacy =
      ApiResult.success(const []);
  ApiResult<void> stored = ApiResult.success();
  final calls = <Object>[];

  Future<ApiResult<T>> _answer<T>(Object call, ApiResult<T> answer) async {
    calls.add(call);
    return answer;
  }

  @override
  Future<ApiResult<List<AdminPartner>>> all() => _answer('all', list);

  @override
  Future<ApiResult<List<LegacyAttractionPartner>>> legacyAttractions() =>
      _answer('legacy', legacy);

  @override
  Future<ApiResult<void>> add(
          {required String name,
          required String email,
          required String serviceType}) =>
      _answer(('add', name, email, serviceType), stored);

  @override
  Future<ApiResult<void>> disable(int id) => _answer(('disable', id), stored);

  @override
  Future<ApiResult<void>> activate(int id) => _answer(('activate', id), stored);

  @override
  Future<ApiResult<void>> retire(
          int id, List<Map<String, dynamic>> listingDecisions) =>
      _answer(('retire', id, listingDecisions.length), stored);
}

class FakeRates implements ExchangeRateRepository {
  @override
  double unitsPerUsd = 6.4;

  /// What the server has stored.
  double stored = 6.5;
  bool canRefresh = true;
  String? refusal;
  final calls = <Object>[];

  @override
  Future<void> refresh() async {
    calls.add('refresh');
    if (canRefresh) unitsPerUsd = stored;
  }

  @override
  Future<ApiResult<double>> save(double rate) async {
    calls.add(rate);
    if (refusal case final reason?) return ApiResult.failure(reason);
    return ApiResult.success(stored = rate);
  }
}

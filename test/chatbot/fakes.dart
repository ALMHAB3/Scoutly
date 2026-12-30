import 'package:flutter/foundation.dart';
import 'package:scoutly/core/services/api_result.dart';
import 'package:scoutly/features/chatbot/data/chat_history_store.dart';
import 'package:scoutly/features/chatbot/data/chat_repository.dart';
import 'package:scoutly/features/chatbot/data/package_repository.dart';
import 'package:scoutly/models/chat.dart';
import 'package:scoutly/models/package_booking.dart';
import 'package:scoutly/models/travel_package_proposal.dart';
import 'package:scoutly/models/user_model.dart';

/// An answer of Scoutly AI.
ApiResult<ChatReply> reply(
  String text, {
  Map<String, dynamic>? package,
  Map<String, dynamic>? plan,
  Map<String, dynamic>? itinerary,
}) =>
    ApiResult.success(
        (text: text, package: package, plan: plan, itinerary: itinerary));

class FakeChatRepository implements ChatRepository {
  final calls = <String>[];

  Future<ApiResult<ChatReply>> Function(
          String message, void Function(String text) onText) onAsk =
      (message, _) async => reply('About $message');

  /// The number of the talk each message was sent in.
  final talks = <String>[];

  @override
  Future<ApiResult<ChatReply>> ask(
    String message, {
    required String sessionId,
    required String requestId,
    required String language,
    required void Function(String text) onText,
  }) {
    calls.add('ask $language $message');
    talks.add(sessionId);
    return onAsk(message, onText);
  }

  @override
  Future<void> cancel(
          {required String sessionId, required String requestId}) async =>
      calls.add('cancel');
}

class FakeChatHistoryStore implements ChatHistoryStore {
  FakeChatHistoryStore([List<ChatSession> sessions = const []])
      : saved = [...sessions];

  final List<ChatSession> saved;
  bool isBroken = false;

  @override
  Future<List<ChatSession>> sessions() async =>
      isBroken ? throw StateError('unreadable') : [...saved];

  @override
  Future<void> save(ChatSession session) async {
    if (isBroken) throw StateError('full');
    saved
      ..removeWhere((other) => other.id == session.id)
      ..insert(0, session);
  }

  @override
  Future<void> delete(String id) async =>
      saved.removeWhere((session) => session.id == id);
}

class FakePackageRepository implements PackageRepository {
  final calls = <String>[];

  ApiResult<PackageOutcome> quoted =
      ApiResult.success(const PackageOutcome(200, {}));
  Future<ApiResult<PackageOutcome>> Function(PackageBookingDraft draft)
      onConfirm = (_) async => ApiResult.success(const PackageOutcome(201, {
            'reference': 'PK-1',
            'bookings': [
              {
                'type': 'hotel',
                'summary': 'hotel summary',
                'reference': 'PK-1-1',
                'price': 268.8,
              },
              {
                'type': 'visa',
                'summary': 'visa',
                'reference': 'PK-1-VISA',
                'status': 'requested',
                'price': null,
              },
            ],
          }));
  PackageBookingDraft? confirmed;

  @override
  UserModel? user = UserModel.fromJson(const {
    'id': 1,
    'name': 'Salem',
    'email': 'a@example.com',
    'phone': '0911234567',
    'role': 'customer',
  });

  @override
  final ValueNotifier<bool?> livePayments = ValueNotifier(null);

  @override
  void readPaymentMode() => calls.add('payment mode');

  @override
  Future<ApiResult<PackageOutcome>> quote(
      TravelPackageProposal proposal) async {
    calls.add('quote ${proposal.total}');
    return quoted;
  }

  @override
  Future<ApiResult<PackageOutcome>> confirm(PackageBookingDraft draft) {
    calls.add('confirm paid by ${draft.attemptId}');
    confirmed = draft;
    return onConfirm(draft);
  }
}

/// One service of a package; the server may put two flights in it.
Map<String, dynamic> packageItem(String type,
        {num? price, int id = 7, int passengers = 1}) =>
    {
      'type': type,
      if (type != 'visa') 'ref': '${type[0].toUpperCase()}$id',
      'summary': '$type summary',
      'price': price,
      'details': switch (type) {
        'flight' => {
            'listing_id': id,
            'seat_class': 'economy',
            'passengers': passengers,
            'airline': 'Scoutly Air',
            'flight_number': 'ZT $id',
            'origin_code': 'MJI',
            'origin_city': 'Tripoli',
            'destination_code': 'BEN',
            'destination_city': 'Benghazi',
            'departure_time': '2026-12-11T08:00:00',
            'arrival_time': '2026-12-11T09:05:00',
          },
        _ => {'listing_id': id},
      },
    };

Map<String, dynamic> packageJson(List<Map<String, dynamic>> items,
        {double total = 100, DateTime? expires}) =>
    {
      'package_id': '6b0f3c7e-1f1e-4a51-9a4e-0d6b7f1d2c3a',
      'currency': 'USD',
      'items': items,
      'total': total,
      'travelers': 1,
      'expires_at': (expires ?? DateTime.utc(2099)).toIso8601String(),
    };

TravelPackageProposal package(List<Map<String, dynamic>> items,
        {double total = 100, DateTime? expires}) =>
    TravelPackageProposal.tryParse(
        packageJson(items, total: total, expires: expires))!;

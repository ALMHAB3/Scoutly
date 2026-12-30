import 'itinerary_plan.dart';
import 'travel_package_proposal.dart';

/// What the customer or Scoutly AI said.
class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final bool isItinerary;
  final Map<String, dynamic>? itineraryData;
  final bool isSavedItinerary;

  /// Travel package proposed by Scoutly AI (the `package` event).
  final Map<String, dynamic>? packageData;

  /// Day plan made by the server (the `itinerary` event). [itineraryData] is
  /// only for older messages, read from the text of the answer.
  final Map<String, dynamic>? planData;

  const ChatMessage({
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.isItinerary = false,
    this.itineraryData,
    this.isSavedItinerary = false,
    this.packageData,
    this.planData,
  });

  ItineraryPlan? get plan => ItineraryPlan.tryParse(planData);

  TravelPackageProposal? get travelPackage =>
      TravelPackageProposal.tryParse(packageData);

  /// The same message with its day plan saved.
  ChatMessage saved() => ChatMessage(
        text: text,
        isUser: isUser,
        timestamp: timestamp,
        isItinerary: isItinerary,
        itineraryData: itineraryData,
        isSavedItinerary: true,
        packageData: packageData,
        planData: planData,
      );

  Map<String, dynamic> toJson() => {
        'text': text,
        'is_user': isUser,
        'timestamp': timestamp.toIso8601String(),
        'is_itinerary': isItinerary,
        'itinerary_data': itineraryData,
        'is_saved_itinerary': isSavedItinerary,
        if (packageData != null) 'package_data': packageData,
        if (planData != null) 'plan_data': planData,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        text: json['text'] as String,
        isUser: json['is_user'] as bool,
        timestamp: DateTime.parse(json['timestamp'] as String),
        isItinerary: json['is_itinerary'] as bool? ?? false,
        itineraryData: json['itinerary_data'] as Map<String, dynamic>?,
        isSavedItinerary: json['is_saved_itinerary'] as bool? ?? false,
        packageData: json['package_data'] is Map
            ? Map<String, dynamic>.from(json['package_data'] as Map)
            : null,
        planData: json['plan_data'] is Map
            ? Map<String, dynamic>.from(json['plan_data'] as Map)
            : null,
      );
}

/// A talk with Scoutly AI, as it is kept on this device.
class ChatSession {
  final String id;
  final String title;
  final DateTime savedAt;
  final List<ChatMessage> messages;

  const ChatSession({
    required this.id,
    required this.title,
    required this.savedAt,
    required this.messages,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'saved_at': savedAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) => ChatSession(
        id: json['id'] as String,
        title: json['title'] as String,
        savedAt: DateTime.parse(json['saved_at'] as String),
        messages: (json['messages'] as List)
            .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
            .toList(),
      );
}

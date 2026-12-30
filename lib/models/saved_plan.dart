import 'itinerary_plan.dart';

/// A day plan the customer kept, exactly as the server made it.
class SavedPlan {
  const SavedPlan({required this.id, required this.plan});

  final String id;
  final ItineraryPlan plan;

  /// Null when the kept data is no plan any more.
  static SavedPlan? tryParse(Object? json) {
    if (json is! Map || json['id'] is! String || json['plan'] is! Map) {
      return null;
    }
    final plan =
        ItineraryPlan.tryParse(Map<String, dynamic>.from(json['plan'] as Map));
    return plan == null
        ? null
        : SavedPlan(id: json['id'] as String, plan: plan);
  }

  Map<String, dynamic> toJson() => {'id': id, 'plan': plan.toJson()};
}

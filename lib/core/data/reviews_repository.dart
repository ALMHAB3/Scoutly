import '../../models/review_model.dart';
import '../api/api_client.dart';
import '../api/session.dart';
import '../services/api_result.dart';

/// What customers write about a hotel, a car or a place.
class ReviewsRepository {
  const ReviewsRepository();

  Future<ApiResult<List<ReviewModel>>> of(String itemId) =>
      ApiClient.instance.list('/reviews', 'reviews', ReviewModel.fromJson,
          query: {'item_id': itemId});

  Future<ApiResult<ReviewModel>> send({
    required String itemId,
    required String itemType,
    required double rating,
    required String comment,
  }) {
    final now = DateTime.now();
    final review = ReviewModel(
      id: now.millisecondsSinceEpoch.toString(),
      itemId: itemId,
      itemType: itemType,
      userName: Session.instance.user?.name ?? 'Scoutly User',
      rating: rating,
      comment: comment,
      createdAt: now,
    );
    return ApiClient.instance.request((http) async {
      final answer = await http.post('/reviews', data: review.toJson());
      return ReviewModel.fromJson(
          answer.data['review'] as Map<String, dynamic>);
    });
  }
}

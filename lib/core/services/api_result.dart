/// نتيجة موحّدة لكل عمليات الـ API — تُغلّف حالة النجاح والفشل في نوع واحد.
/// الـ Controllers تتعامل مع ApiResult فقط ولا تعالج exceptions مباشرةً.
class ApiResult<T> {
  final T? data;
  final String? errorMessage;
  final bool isSuccess;

  const ApiResult._({this.data, this.errorMessage, required this.isSuccess});

  factory ApiResult.success([T? data]) =>
      ApiResult._(data: data, isSuccess: true);

  factory ApiResult.failure(String message) =>
      ApiResult._(errorMessage: message, isSuccess: false);

  bool get isFailure => !isSuccess;

  @override
  String toString() => isSuccess
      ? 'ApiResult.success(data: $data)'
      : 'ApiResult.failure($errorMessage)';
}

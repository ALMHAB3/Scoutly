class PaymentAttemptReceipt {
  final int? attemptId;
  final bool paid;
  final String status;

  const PaymentAttemptReceipt({
    required this.attemptId,
    required this.paid,
    required this.status,
  });

  /// The gateway has not answered yet (e.g. the card page is still open).
  bool get pending => status == 'pending';

  factory PaymentAttemptReceipt.fromJson(Map<String, dynamic> json) {
    final rawId = json['attempt_id'];
    return PaymentAttemptReceipt(
      attemptId: rawId is num ? rawId.toInt() : int.tryParse('$rawId'),
      paid: json['paid'] == true,
      status: (json['status'] ??
              (json['paid'] == true
                  ? 'success'
                  : json['pending'] == true
                      ? 'pending'
                      : 'failed'))
          .toString(),
    );
  }
}

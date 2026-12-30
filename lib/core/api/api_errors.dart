import 'dart:convert';

import 'package:dio/dio.dart';

import '../../global_widgets/locale_controller.dart';
import '../../l10n/app_localizations.dart';

/// An error whose message is already written for the user, in their language.
class UserFacingException implements Exception {
  final String message;
  const UserFacingException(this.message);

  @override
  String toString() => message;
}

/// Texts in the language the user picked, for messages built outside a
/// widget tree.
AppLocalizations get currentTexts =>
    lookupAppLocalizations(LocaleController.instance.locale);

/// Text to show the user for an unexpected [error]: its own message when it
/// was written for the user, otherwise a general one in their language.
String userErrorText(Object error) =>
    error is UserFacingException ? error.message : currentTexts.genericError;

/// Why a request to the server failed, in the user's language.
Future<String> requestErrorText(Object error) async {
  final l10n = currentTexts;
  if (error is UserFacingException) return error.message;
  if (error is! DioException) return l10n.errorRequestFailed;

  final serverSays = await _reasonOf(error.response?.data);
  final message = serverSays?.trim();
  if (message != null && message.isNotEmpty) {
    final known = serverErrorText(message, l10n);
    if (known != null) return known;
    // A server sentence is shown when it is already in the user's
    // language; codes and texts in the other language are replaced.
    final isArabicText = RegExp(r'[\u0600-\u06FF]').hasMatch(message);
    final isCode = RegExp(r'^[A-Z][A-Z0-9_]+$').hasMatch(message);
    final arabicUi = l10n.localeName.startsWith('ar');
    if (!isCode && isArabicText == arabicUi) return message;
  }

  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return l10n.errorTimeout;
    case DioExceptionType.connectionError:
      return l10n.errorServerUnreachable;
    default:
      break;
  }
  if ((error.response?.statusCode == 400 ||
          error.response?.statusCode == 422) &&
      l10n.localeName.startsWith('ar')) {
    final path = error.requestOptions.path;
    if (path.endsWith('/auth/register') ||
        path.endsWith('/auth/register/code') ||
        path.endsWith('/auth/login')) {
      return _arabicAuthValidationError(message);
    }
  }
  return switch (error.response?.statusCode) {
    400 || 422 => l10n.errorCheckInput,
    401 => l10n.errorSessionExpired,
    403 => l10n.errorNoPermission,
    404 => l10n.errorNotAvailable,
    409 => l10n.errorConflict,
    429 => l10n.errorTooManyRequests,
    final status when status != null && status >= 500 =>
      l10n.errorServiceUnavailable,
    null => l10n.errorServerUnreachable,
    _ => l10n.errorRequestFailed,
  };
}

/// The reason in an answer; one that was asked for as a stream is read first.
Future<String?> _reasonOf(Object? answer) async {
  if (answer is! ResponseBody) return serverReason(answer);
  final text =
      await answer.stream.cast<List<int>>().transform(utf8.decoder).join();
  try {
    return serverReason(jsonDecode(text));
  } on FormatException {
    return null;
  }
}

/// What the server gives as the reason of a refusal: a code or a sentence.
String? serverReason(Object? data) {
  if (data is! Map) return null;

  final errors = data['errors'];
  if (errors is Map) {
    for (final error in errors.values) {
      if (error is String && error.trim().isNotEmpty) return error;
      if (error is List) {
        for (final message in error) {
          if (message is String && message.trim().isNotEmpty) return message;
        }
      }
    }
  }

  for (final key in ['message', 'detail', 'error']) {
    final message = data[key];
    if (message is String && message.trim().isNotEmpty) return message;
  }
  return null;
}

String _arabicAuthValidationError(String? message) {
  if (message == null || message.isEmpty) {
    return 'تحقق من البيانات المدخلة ثم أعد المحاولة.';
  }

  final normalized = message.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  if (normalized == 'the email has already been taken') {
    return 'هذا البريد الإلكتروني مسجل في Scoutly بالفعل. سجّل الدخول أو استخدم بريداً آخر.';
  }
  if (normalized == 'the provided credentials are incorrect') {
    return 'البريد الإلكتروني أو كلمة المرور غير صحيحة.';
  }
  if (normalized == 'invalid registration details') {
    return 'تعذر قبول بيانات التسجيل. تحقق من الاسم والبريد، وأن كلمة المرور لا تقل عن 8 أحرف وتتطابق مع التأكيد.';
  }
  if (normalized == 'the given data was invalid') {
    return 'تعذر قبول البيانات المدخلة. راجع الحقول المطلوبة وحاول مجدداً.';
  }

  final missingParameter =
      RegExp(r"required request parameter '([^']+)'", caseSensitive: false)
          .firstMatch(message);
  if (missingParameter != null) {
    final field = switch (missingParameter.group(1)) {
      'name' => 'الاسم',
      'email' => 'البريد الإلكتروني',
      'phone' => 'رقم الهاتف',
      'password' => 'كلمة المرور',
      'password_confirmation' => 'تأكيد كلمة المرور',
      _ => 'أحد الحقول المطلوبة',
    };
    return 'أكمل حقل $field للمتابعة.';
  }

  return 'تعذر قبول البيانات: $message';
}

/// The user's-language text for an error code the server sends as its
/// message, or null for any other message.
String? serverErrorText(String message, AppLocalizations l10n) =>
    switch (message.trim()) {
      'Unauthenticated' => l10n.errorSessionExpired,
      'BOOKING_SCHEDULE_CONFLICT' => l10n.bookingScheduleConflict,
      'FLIGHT_SCHEDULE_CONFLICT' => l10n.flightScheduleConflict,
      'The code is invalid or expired.' => l10n.errorCodeInvalid,
      'Enter a valid email address.' => l10n.authInvalidEmail,
      'EMAIL_NOT_CONFIGURED' || 'EMAIL_NOT_SENT' => l10n.errorEmailNotSent,
      'ANNOUNCEMENTS_NOT_INSTALLED' => l10n.announcementNotInstalled,
      'ANNOUNCEMENT_IMAGE_TOO_LARGE' => l10n.announcementImageTooLarge,
      'ANNOUNCEMENT_IMAGE_TYPE' => l10n.errorPhotoType,
      'ANNOUNCEMENT_OFFER_REQUIRED' => l10n.announcementOfferRequired,
      'ADMIN_REQUESTS_NOT_INSTALLED' => l10n.requestsNotInstalled,
      'PASSPORT_REQUEST_PENDING' => l10n.passportAlreadyPending,
      'PASSPORT_PHOTO_TYPE' => l10n.errorPhotoType,
      'TRIP_REQUEST_PENDING' => l10n.tripRequestAlreadyPending,
      'TRIP_REQUEST_NOT_PAYABLE' => l10n.tripRequestNotPayable,
      'REVIEW_REASON_REQUIRED' => l10n.requestReasonRequired,
      'REQUEST_ALREADY_REVIEWED' => l10n.requestAlreadyReviewed,
      'OFFER_DISCOUNT_INVALID' => l10n.adminOriginalPriceInvalid,
      'OFFER_PRICE_REQUIRED' => l10n.adminOfferPriceRequired,
      'USERNAME_TAKEN' => l10n.usernameTaken,
      'USERNAME_INVALID' => l10n.usernameRules,
      'USERNAME_UNAVAILABLE' => l10n.usernameUnavailable,
      'TAXI_COMING_SOON' => l10n.errorTaxiComingSoon,
      'TAXI_SCHEDULE_CONFLICT' => l10n.transferScheduleConflict,
      'CAR_SOLD_OUT' => l10n.errorCarSoldOut,
      'HOTEL_SOLD_OUT' => l10n.errorHotelSoldOut,
      'PACKAGE_ITEM_UNAVAILABLE' => l10n.packageItemUnavailable,
      'PACKAGE_PRICE_CHANGED' => l10n.errorPackagePriceChanged,
      'PAYMENT_REQUIRED' => l10n.errorPaymentRequired,
      'PAYMENT_AMOUNT_MISMATCH' => l10n.errorPaymentAmountMismatch,
      'PAYMENT_AMOUNT_TOO_LOW' => l10n.errorPaymentAmountTooLow,
      'PAYMENT_ATTEMPT_FAILED' => l10n.errorPaymentFailed,
      'PAYMENT_GATEWAY_ERROR' ||
      'GATEWAY_UNREACHABLE' ||
      'INVALID_RESPONSE' =>
        l10n.errorPaymentGateway,
      'TRANSFER_TOO_MANY_PASSENGERS' => l10n.errorTransferTooManyPassengers,
      'REVIEW_REQUIRES_BOOKING' => l10n.errorReviewRequiresBooking,
      'CHAT_LIMIT_REACHED' => l10n.errorChatLimitReached,
      'Today is already over for this plan; choose a later start_date' =>
        l10n.planTripTodayOver,
      'start_date is in the past' => l10n.planTripTodayOver,
      'TAXI_DRIVER_DETAILS_UNAVAILABLE' =>
        l10n.errorTaxiDriverDetailsUnavailable,
      _ => null,
    };

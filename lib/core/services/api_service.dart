import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:shared_preferences/shared_preferences.dart';

import 'secure_token_store.dart';
import 'secure_local_store.dart';

import '../../models/announcement_model.dart';
import '../../models/payment_method_option.dart';
import '../../models/payment_session.dart';
import '../../models/payment_attempt_receipt.dart';
import 'kept_payments.dart';
import '../../models/review_model.dart';
import '../../models/booking_model.dart';
import '../../models/travel_package_model.dart';
import '../../models/mock_data_service.dart';
import '../../models/flight_model.dart';
import '../../models/flight_seat_map.dart';
import '../../models/flight_booking_model.dart';
import '../../models/hotel_model.dart';
import '../../models/hotel_destination_suggestion.dart';
import '../../models/car_model.dart';
import '../../models/attraction_model.dart';
import '../../models/attraction_place_suggestion.dart';
import '../../models/attraction_search_page.dart';
import '../../models/attraction_map_viewport.dart';
import '../../models/transfer_model.dart';
import '../../models/trip_model.dart';
import '../../models/user_model.dart';
import '../../models/travel_preferences.dart';
import '../../global_widgets/locale_controller.dart';
import '../../l10n/app_localizations.dart';
import '../utils/hotel_geo.dart';
import '../utils/car_geo.dart';
import 'api_result.dart';
import '../../models/exchange_rates.dart';
import '../../models/map_search_result.dart';
import '../../models/admin_dashboard_model.dart';
import '../../models/partner_dashboard_model.dart';
import '../../models/legacy_attraction_review_model.dart';
import '../../models/customer_request.dart';
import '../../models/visa_application.dart';
import '../../models/travel_package_proposal.dart';
import '../../models/offer_booking_request.dart';
import '../../models/passport_profile.dart';

/// طبقة الشبكة المركزية — كل التواصل مع Spring Boot API يمر من هنا.
/// الـ Controllers لا تُنشئ Dio مباشرةً أبداً، بل تستدعي ApiService.instance.
///
/// ── وضع المحاكاة (Mock Mode) ──────────────────────────────────────────────
/// [useMockMode] لما يكون true، كل دوال المصادقة (login/register/forgot
/// password/verify/reset/logout/profile) بترجع استجابات وهمية ناجحة بدل ما
/// تكلم باك اند حقيقي — بمحاكاة تأخير شبكة واقعي، عشان تقدر تختبر كل شاشات
/// الـ UI (loading states, transitions, error handling) من غير باك اند شغال.
///
/// كود التحقق الوهمي المقبول هو [mockVerificationCode] — أي كود تاني هيفشل
/// عمداً عشان تقدر تختبر مسار الخطأ وعداد المحاولات في شاشة verify code.
///
/// عند جاهزية الـ Backend:
///  1. خلي [useMockMode] = false.
///  2. غيّر قيمة [baseUrl] للعنوان الحقيقي.
///  3. Use only endpoints implemented and authorized by the Spring API.
class ApiService {
  Future<ExchangeRates> exchangeRates() async {
    final response = await _dio.get('/exchange-rates');
    return ExchangeRates.fromJson(Map<String, dynamic>.from(response.data));
  }

  /// Driving route along the road network through [points] (latitude,
  /// longitude pairs, in travel order). Returns null when routing is
  /// unavailable, so callers can keep the straight line.
  Future<List<(double, double)>?> drivingRoute(
      List<(double, double)> points) async {
    if (points.length < 2) return null;
    try {
      final response = await _dio.get(
        '/routes/driving',
        queryParameters: {
          'points': points.map((p) => '${p.$1},${p.$2}').join(';'),
        },
      );
      final data = response.data;
      if (data is! Map || data['source'] != 'osrm') return null;
      final raw = data['points'];
      if (raw is! List || raw.length < 2) return null;
      final route = <(double, double)>[];
      for (final point in raw) {
        if (point is! List || point.length < 2) return null;
        final lat = (point[0] as num?)?.toDouble();
        final lon = (point[1] as num?)?.toDouble();
        if (lat == null || lon == null) return null;
        route.add((lat, lon));
      }
      return route;
    } catch (_) {
      return null;
    }
  }

  /// Admin-managed USD -> LYD reference rate (public).
  Future<double> lydRate() async {
    final response = await _dio.get('/exchange-rates/lyd');
    final rate = double.tryParse('${response.data['rate']}');
    if (rate == null || !rate.isFinite || rate <= 0) {
      throw const FormatException('Invalid LYD rate');
    }
    return rate;
  }

  /// Admin only: saves a new USD -> LYD rate and returns the stored value.
  Future<ApiResult<double>> updateLydRate(double rate) {
    return _request(() async {
      final response = await _dio.put(
        '/admin/settings/lyd-rate',
        data: {'rate': rate},
      );
      final saved = double.tryParse('${response.data['rate']}');
      if (saved == null || saved <= 0) {
        throw const FormatException('Invalid LYD rate');
      }
      return saved;
    });
  }

  static final ApiService instance = ApiService._();
  ApiService._();

  static final ValueNotifier<int> flightTripsRevision = ValueNotifier(0);
  static final ValueNotifier<int> bookingsRevision = ValueNotifier(0);
  static final ValueNotifier<int> transfersRevision = ValueNotifier(0);

  static const String _configuredBaseUrl =
      String.fromEnvironment('SCOUTLY_API_URL');
  static String get baseUrl {
    if (_configuredBaseUrl.isNotEmpty) return _configuredBaseUrl;

    // Android emulators need 10.0.2.2 to reach the host machine. Physical
    // devices should provide a LAN IP via --dart-define=SCOUTLY_API_URL or by
    // setting the environment before running the app.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080/api';
    }
    if (kIsWeb) return '/api';
    return 'http://127.0.0.1:8080/api';
  }

  // ── Mock Mode ───────────────────────────────────────────────────────────
  static const bool useMockMode = false;
  static const String demoPasswordResetCode = '123456';

  static bool isDemoPasswordResetHost(String host) {
    final normalized = host.trim().toLowerCase();
    return normalized == 'localhost' ||
        normalized == '127.0.0.1' ||
        normalized.endsWith('.replit.dev');
  }

  /// The preview-only reset flow never calls the account API or changes a
  /// real account. Published domains do not enable this demonstration path.
  bool get isDemoPasswordResetEnabled =>
      kIsWeb && isDemoPasswordResetHost(Uri.base.host);
  static const String mockVerificationCode = '123456';
  static const Duration _mockDelay = Duration(milliseconds: 700);
  static const bool socialAuthConfigured = false;

  late final Dio _dio;
  UserModel? currentUser;

  /// Callback يُنادى تلقائياً عند 401 من أي endpoint.
  SessionExpiredCallback? onSessionExpired;

  bool _initialized = false;
  CancelToken? _attractionSearchCancelToken;
  CancelToken? _attractionSuggestionCancelToken;
  CancelToken? _attractionMapCancelToken;
  final Map<String, _TimedSuggestionCache> _attractionSuggestionCache = {};

  void cancelAttractionRequests() {
    _attractionSearchCancelToken?.cancel('Landmark search superseded');
    _attractionSuggestionCancelToken?.cancel('Landmark suggestions superseded');
    _attractionMapCancelToken?.cancel('Landmark map request superseded');
    _attractionSearchCancelToken = null;
    _attractionSuggestionCancelToken = null;
    _attractionMapCancelToken = null;
  }

  void cancelAttractionMapRequest() {
    _attractionMapCancelToken?.cancel('Landmark map viewport superseded');
    _attractionMapCancelToken = null;
  }

  Future<ApiResult<List<MapSearchResult>>> searchGoogleMaps({
    required String query,
    required double latitude,
    required double longitude,
    required String category,
    String language = 'ar',
    int limit = 10,
  }) async {
    return _request(() async {
      final response = await _dio.get(
        '/maps/search',
        queryParameters: {
          'query': query,
          'lat': latitude,
          'lng': longitude,
          'category': category,
          'language': language.toLowerCase().startsWith('ar') ? 'ar' : 'en',
          'limit': limit,
        },
      );

      final items = response.data['results'] as List? ?? [];

      return items
          .map((item) => MapSearchResult.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  /// Lets tests answer HTTP calls without a server.
  @visibleForTesting
  set httpClientAdapterForTesting(HttpClientAdapter adapter) {
    init();
    _dio.httpClientAdapter = adapter;
  }

  void init() {
    if (_initialized) return;
    _initialized = true;

    _dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.path == _refreshPath) return handler.next(options);
          final token = await _currentToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
            _sessionEnded = false;
          }
          handler.next(options);
        },
        onError: (e, handler) async {
          final sent = e.requestOptions.headers['Authorization'];
          if (e.response?.statusCode != 401 || sent == null) {
            return handler.next(e);
          }
          if (e.requestOptions.extra[_retriedKey] != true) {
            final renewal = await _renewAfter401(sent.toString());
            if (renewal == _Renewal.renewed) {
              try {
                return handler.resolve(await _retry(e.requestOptions));
              } on DioException catch (retryError) {
                return handler.next(retryError);
              }
            }
            // No answer about the session: keep it for the next attempt.
            if (renewal == _Renewal.unreachable) return handler.next(e);
          }
          // Requests that fail together end the session once.
          final alreadyEnded = _sessionEnded;
          _sessionEnded = true;
          await _clearToken();
          await _clearLocalUser();
          currentUser = null;
          if (!alreadyEnded) onSessionExpired?.call();
          handler.next(e);
        },
      ),
    );
  }

  // ── Session renewal ───────────────────────────────────────────────────────

  static const _refreshPath = '/auth/refresh';
  static const _retriedKey = 'retriedAfterRefresh';

  /// Tells the server this app version can renew its session, so sign-in may
  /// answer with a short access token and a refresh token.
  static final _signInOptions = Options(headers: {'X-Session-Refresh': '1'});

  bool _sessionEnded = false;

  /// The one renewal in flight. A refresh token works once, so requests that
  /// expire together must share it.
  Future<_Renewal>? _renewing;

  /// The access token, renewed first when it is about to expire. Public
  /// endpoints answer an expired token as a guest instead of with 401, so
  /// waiting for a 401 is not enough.
  Future<String?> _currentToken() async {
    final expiry = await _tokens.readExpiry();
    if (expiry != null &&
        DateTime.now().isAfter(expiry.subtract(const Duration(minutes: 1)))) {
      await _renew();
    }
    return _getToken();
  }

  Future<_Renewal> _renewAfter401(String sentAuthorization) async {
    final current = await _getToken();
    // Another request has renewed the session in the meantime.
    if (current != null && 'Bearer $current' != sentAuthorization) {
      return _Renewal.renewed;
    }
    return _renew();
  }

  Future<_Renewal> _renew() =>
      _renewing ??= _requestRenewal().whenComplete(() => _renewing = null);

  Future<_Renewal> _requestRenewal() async {
    final refreshToken = await _tokens.readRefreshToken();
    if (refreshToken == null) return _Renewal.rejected;
    try {
      final res =
          await _dio.post(_refreshPath, data: {'refresh_token': refreshToken});
      // Signed out, or in as someone else, while waiting: drop the answer.
      if (await _tokens.readRefreshToken() != refreshToken) {
        return _Renewal.rejected;
      }
      await _saveSession(res.data as Map<String, dynamic>);
      return _Renewal.renewed;
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) return _Renewal.unreachable;
      if (await _tokens.readRefreshToken() == refreshToken) {
        await _tokens.forgetRefreshToken();
      }
      return _Renewal.rejected;
    } catch (error) {
      debugPrint('Session renewal failed: $error');
      return _Renewal.unreachable;
    }
  }

  Future<Response<dynamic>> _retry(RequestOptions options) {
    options.extra[_retriedKey] = true;
    final data = options.data;
    // A form can be sent only once.
    if (data is FormData) options.data = data.clone();
    return _dio.fetch(options);
  }

  Future<void> _saveSession(Map<String, dynamic> data) {
    final seconds = data['expires_in'];
    return _tokens.writeSession(
      data['token'] as String,
      refreshToken: data['refresh_token'] as String?,
      expiresAt: seconds is num
          ? DateTime.now().add(Duration(seconds: seconds.toInt()))
          : null,
    );
  }

  // ── Auth ─────────────────────────────────────────────────────────────────

  Future<ApiResult<UserModel>> login({
    required String email,
    required String password,
  }) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        final user = _mockUser(email);
        await _saveToken('mock-token-${user.id}');
        await _saveUserLocally(user);
        currentUser = user;
        return user;
      });
    }
    return _request(() async {
      final res = await _dio.post(
        '/auth/login',
        data: {'email': email, 'password': password},
        options: _signInOptions,
      );
      final user = UserModel.fromJson(res.data['user'] as Map<String, dynamic>);
      await _saveSession(res.data as Map<String, dynamic>);
      await _saveUserLocally(user);
      currentUser = user;
      return user;
    });
  }

  /// دخول عن طريق Google/Apple — الباك اند بيتحقق من الـ idToken فعليًا
  /// مع Google/Apple (ما تتحققش أبدًا من التطبيق نفسه، ده غير آمن).
  Future<ApiResult<UserModel>> loginWithSocial({
    required String provider,
    required String idToken,
  }) async {
    if (!socialAuthConfigured) {
      return ApiResult<UserModel>.failure(_l10n.errorSocialSignInUnavailable);
    }
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        final user = _mockUser('$provider-user@scoutly.app');
        await _saveToken('mock-token-${user.id}');
        await _saveUserLocally(user);
        currentUser = user;
        return user;
      });
    }
    return _request(() async {
      final res = await _dio.post(
        '/auth/social-login',
        data: {'provider': provider, 'id_token': idToken},
      );
      final user = UserModel.fromJson(res.data['user'] as Map<String, dynamic>);
      await _saveSession(res.data as Map<String, dynamic>);
      await _saveUserLocally(user);
      currentUser = user;
      return user;
    });
  }

  Future<MultipartFile> _profilePhotoPart(
    XFile photo, {
    String filenamePrefix = 'profile',
  }) async {
    const maxBytes = 5 * 1024 * 1024;
    final extension = photo.name.contains('.')
        ? photo.name.split('.').last.toLowerCase()
        : '';
    var mimeType = photo.mimeType?.split(';').first.trim().toLowerCase();

    if (mimeType == null ||
        mimeType.isEmpty ||
        mimeType == 'application/octet-stream') {
      mimeType = switch (extension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => '',
      };
    }
    if (mimeType == 'image/jpg') mimeType = 'image/jpeg';
    if (!const {'image/jpeg', 'image/png', 'image/webp'}.contains(mimeType)) {
      throw UserFacingException(_l10n.errorPhotoType);
    }

    final length = await photo.length();
    if (length == 0 || length > maxBytes) {
      throw UserFacingException(_l10n.errorPhotoTooLarge);
    }
    final bytes = await photo.readAsBytes();
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw UserFacingException(_l10n.errorPhotoTooLarge);
    }

    final extensionForType =
        mimeType == 'image/jpeg' ? 'jpg' : mimeType.substring('image/'.length);
    return MultipartFile.fromBytes(
      bytes,
      filename: '$filenamePrefix.$extensionForType',
      contentType: DioMediaType.parse(mimeType),
    );
  }

  Future<ApiResult<UserModel>> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    String? username,
    XFile? photo,
  }) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        final user = UserModel(
          id: DateTime.now().millisecondsSinceEpoch,
          name: name,
          email: email,
          phone: phone,
          username: username,
        );
        await _saveToken('mock-token-${user.id}');
        await _saveUserLocally(user);
        currentUser = user;
        return user;
      });
    }
    return _request(() async {
      final formData = FormData.fromMap({
        'name': name,
        'email': email,
        'phone': phone,
        'password': password,
        'password_confirmation': password,
        if (username != null) 'username': username,
        if (photo != null) 'photo': await _profilePhotoPart(photo),
      });
      final res = await _dio.post('/auth/register',
          data: formData, options: _signInOptions);
      final user = UserModel.fromJson(res.data['user'] as Map<String, dynamic>);
      await _saveSession(res.data as Map<String, dynamic>);
      await _saveUserLocally(user);
      currentUser = user;
      return user;
    });
  }

  Future<ApiResult<void>> sendResetCode({required String email}) async {
    if (isDemoPasswordResetEnabled) {
      return ApiResult<void>.success();
    }
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
      });
    }
    return _request(() async {
      await _dio.post('/auth/forgot-password', data: {'email': email});
    });
  }

  Future<ApiResult<void>> verifyResetCode({
    required String email,
    required String code,
  }) async {
    if (isDemoPasswordResetEnabled) {
      return code == demoPasswordResetCode
          ? ApiResult<void>.success()
          : ApiResult<void>.failure(_l10n.errorResetCodeInvalid);
    }
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        if (code != mockVerificationCode) {
          throw UserFacingException(_l10n.errorResetCodeInvalid);
        }
      });
    }
    return _request(() async {
      await _dio.post(
        '/auth/verify-code',
        data: {'email': email, 'code': code},
      );
    });
  }

  Future<ApiResult<void>> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    if (isDemoPasswordResetEnabled) {
      return code == demoPasswordResetCode
          ? ApiResult<void>.success()
          : ApiResult<void>.failure(_l10n.errorResetCodeInvalid);
    }
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
      });
    }
    return _request(() async {
      await _dio.post(
        '/auth/reset-password',
        data: {
          'email': email,
          'code': code,
          'password': newPassword,
          'password_confirmation': newPassword,
        },
      );
    });
  }

  Future<ApiResult<void>> logout() async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        await _clearToken();
        await _clearLocalUser();
        currentUser = null;
      });
    }
    return _request(() async {
      try {
        await _dio.post('/auth/logout');
      } finally {
        try {
          await _clearToken();
        } finally {
          try {
            await _clearLocalUser();
          } finally {
            currentUser = null;
          }
        }
      }
    });
  }

  Future<bool> restoreSession() async {
    final token = await _getToken();
    if (token == null) return false;
    if (useMockMode) {
      await Future.delayed(_mockDelay);
      // نرجّع نفس اليوزر اللي كان مسجّل دخول فعليًا (مش يوزر وهمي ثابت)،
      // وإلا كل إعادة فتح للتطبيق كانت هتحط الكل على حساب "demo" واحد
      // بغض النظر عن مين سجّل دخول فعليًا آخر مرة.
      currentUser ??= await _loadLocalUser();
      return currentUser != null;
    }
    try {
      final res = await _dio.get('/auth/me');
      final user = UserModel.fromJson(res.data['user'] as Map<String, dynamic>);
      currentUser = user;
      await _saveUserLocally(user);
      return true;
    } on DioException catch (error) {
      // Only the server can end the session; being offline must not.
      if (error.response?.statusCode == 401) {
        await _clearToken();
        return false;
      }
      return restoreSavedUser();
    } catch (error) {
      debugPrint('Session check failed: $error');
      return restoreSavedUser();
    }
  }

  /// Opens the app as the account last seen on this device while the server
  /// cannot be asked. Every request is still checked by the server.
  Future<bool> restoreSavedUser() async {
    if (await _getToken() == null) return false;
    try {
      currentUser ??= await _loadLocalUser();
    } catch (error) {
      debugPrint('The saved account could not be read: $error');
    }
    return currentUser != null;
  }

  Future<ApiResult<UserModel>> updateProfile({
    required String name,
    required String phone,
    String? username,
    XFile? photo,
  }) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        final base = currentUser ??
            await _loadLocalUser() ??
            _mockUser('demo@scoutly.app');
        final user = base.copyWith(
          name: name,
          phone: phone,
          username: username,
          photoUrl: photo?.path,
        );
        await _saveUserLocally(user);
        currentUser = user;
        return user;
      });
    }
    return _request(() async {
      final formData = FormData.fromMap({
        'name': name,
        'phone': phone,
        '_method': 'PUT',
        if (username != null) 'username': username,
        if (photo != null) 'photo': await _profilePhotoPart(photo),
      });
      final res = await _dio.post('/profile', data: formData);
      final user = UserModel.fromJson(res.data['user'] as Map<String, dynamic>);
      currentUser = user;
      return user;
    });
  }

  Future<ApiResult<PassportProfile>> getPassportProfile() {
    if (useMockMode) {
      return Future.value(ApiResult.success(const PassportProfile.empty()));
    }
    return _request(() async {
      final response = await _dio.get('/profile/passport');
      return PassportProfile.fromJson(
          Map<String, dynamic>.from(response.data as Map));
    });
  }

  Future<ApiResult<Uint8List>> getPassportImage() {
    if (useMockMode) {
      return Future.value(
          ApiResult.failure('Secure passport storage is unavailable.'));
    }
    return _request(() async {
      final response = await _dio.get<List<int>>(
        '/profile/passport/image',
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const UserFacingException('Passport image is unavailable.');
      }
      return Uint8List.fromList(bytes);
    });
  }

  Future<ApiResult<PassportProfile>> savePassportProfile({
    required String fullName,
    required String dateOfBirth,
    required String gender,
    required String nationality,
    required String passportNumber,
    required String issuingCountry,
    required String passportExpiry,
    XFile? passportPhoto,
  }) {
    if (useMockMode) {
      return Future.value(
          ApiResult.failure('Secure passport storage is unavailable.'));
    }
    return _request(() async {
      final formData = FormData.fromMap({
        'full_name': fullName.trim(),
        'date_of_birth': dateOfBirth.trim(),
        'gender': gender.trim().toUpperCase(),
        'nationality': nationality.trim(),
        'passport_number': passportNumber.trim(),
        'passport_issuing_country': issuingCountry.trim().toUpperCase(),
        'passport_expiry': passportExpiry.trim(),
        if (passportPhoto != null)
          'passport_image': await _profilePhotoPart(
            passportPhoto,
            filenamePrefix: 'passport',
          ),
      });
      final response = await _dio.put('/profile/passport', data: formData);
      final body = Map<String, dynamic>.from(response.data as Map);
      return PassportProfile(
        fullName: fullName.trim(),
        dateOfBirth: dateOfBirth.trim(),
        gender: gender.trim().toUpperCase(),
        nationality: nationality.trim(),
        passportNumber: passportNumber.trim(),
        issuingCountry: issuingCountry.trim().toUpperCase(),
        passportExpiry: passportExpiry.trim(),
        hasImage: body['has_image'] == true,
      );
    });
  }

  Future<ApiResult<void>> deletePassportProfile() {
    if (useMockMode) {
      return Future.value(
          ApiResult.failure('Secure passport storage is unavailable.'));
    }
    return _request(() async {
      await _dio.delete('/profile/passport');
    });
  }

  Future<ApiResult<TravelPreferences>> getTravelPreferences() {
    return _request(() async {
      final response = await _dio.get('/preferences/travel');
      final body = response.data as Map<String, dynamic>;
      final preferences = body['preferences'] ?? body;
      return TravelPreferences.fromJson(preferences as Map<String, dynamic>);
    });
  }

  Future<ApiResult<TravelPreferences>> saveTravelPreferences(
      TravelPreferences preferences) {
    return _request(() async {
      final response = await _dio.put(
        '/preferences/travel',
        data: preferences.toJson(),
      );
      final body = response.data as Map<String, dynamic>;
      final saved = body['preferences'] ?? body;
      return TravelPreferences.fromJson(saved as Map<String, dynamic>);
    });
  }

  /// The server's day plan as it is. It can be without stops, and then its
  /// warnings say why. An empty [interests] list means any kind of place.
  Future<ApiResult<Map<String, dynamic>>> planItinerary({
    required String city,
    required int days,
    required List<String> interests,
    required String budget,
    required String pace,
    DateTime? startDate,
  }) {
    return _request(() async {
      final response = await _dio.post('/itineraries/plan', data: {
        'city': city,
        'days': days,
        'interests': interests,
        'budget': budget,
        'pace': pace,
        if (startDate != null)
          'start_date': DateFormat('yyyy-MM-dd', 'en').format(startDate),
      });
      return Map<String, dynamic>.from(response.data as Map);
    });
  }

  Future<ApiResult<void>> changePassword({
    required String current,
    required String newPass,
  }) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
      });
    }
    return _request(() async {
      await _dio.put(
        '/profile/password',
        data: {
          'current_password': current,
          'password': newPass,
          'password_confirmation': newPass,
        },
      );
    });
  }

  // ── التقييمات (Reviews) ───────────────────────────────────────────────
  // ملحوظة على وضع المحاكاة: التقييمات هنا بتتخزن محليًا على جهازك بس
  // (مش هتظهر لمستخدمين تانيين إلا بعد ربط الباك اند الحقيقي)، عشان كده
  // مش مربوطة بحساب معيّن — بتتشارك بين كل الحسابات على نفس الجهاز، بالظبط
  // زي ما هيحصل فعليًا لما الباك اند يشتغل (تقييمات مشتركة للجميع).
  static const _reviewsKey = 'shared_reviews_v1';

  Future<ApiResult<ReviewModel>> submitReview({
    required String itemId,
    required String itemType,
    required double rating,
    required String comment,
  }) async {
    final userName = currentUser?.name ?? 'Scoutly User';
    final review = ReviewModel(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      itemId: itemId,
      itemType: itemType,
      userName: userName,
      rating: rating,
      comment: comment,
      createdAt: DateTime.now(),
    );
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        final all = await _loadLocalReviews();
        all.insert(0, review);
        await _saveLocalReviews(all);
        return review;
      });
    }
    return _request(() async {
      final res = await _dio.post('/reviews', data: review.toJson());
      return ReviewModel.fromJson(res.data['review'] as Map<String, dynamic>);
    });
  }

  Future<ApiResult<List<ReviewModel>>> getReviews({
    required String itemId,
  }) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        final all = await _loadLocalReviews();
        return all.where((r) => r.itemId == itemId).toList();
      });
    }
    return _request(() async {
      final res = await _dio.get(
        '/reviews',
        queryParameters: {'item_id': itemId},
      );
      return (res.data['reviews'] as List)
          .map((r) => ReviewModel.fromJson(r as Map<String, dynamic>))
          .toList();
    });
  }

  Future<List<ReviewModel>> _loadLocalReviews() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_reviewsKey) ?? [];
    return raw
        .map((e) => ReviewModel.fromJson(jsonDecode(e) as Map<String, dynamic>))
        .toList();
  }

  Future<void> _saveLocalReviews(List<ReviewModel> reviews) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _reviewsKey,
      reviews.map((r) => jsonEncode(r.toJson())).toList(),
    );
  }

  // ── الدفع (Hosted Checkout — أنسب نمط لبوابات MENA زي HyperPay/PayTabs) ──
  // الباك اند هو اللي بيتكلم مع بوابة الدفع الفعلية ويرجّع رابط صفحة دفع
  // مستضافة (Checkout URL)؛ التطبيق بيفتحها في WebView بس، مايكلمش بوابة
  // الدفع مباشرة خالص — ده بيحمي أي بيانات حساسة من التسرّب في التطبيق.

  Future<ApiResult<PaymentSession>> createPaymentCheckout({
    required double amountUsd,
    String currencyCode = 'USD',
    required String description,
    required String referenceId,
    String? paymentMethod,
    bool native = false,
  }) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        return PaymentSession(
          sessionId: 'mock-$referenceId',
          checkoutUrl: 'mock://checkout',
        );
      });
    }
    return _request(() async {
      final res = await _dio.post(
        '/payments/checkout',
        data: {
          'amount': amountUsd,
          'currency': currencyCode.toUpperCase(),
          'description': description,
          'reference_id': referenceId,
          if (paymentMethod != null) 'payment_method': paymentMethod,
          if (native) 'native': true,
          'lang': LocaleController.instance.locale.languageCode,
        },
      );
      return PaymentSession.fromJson(res.data as Map<String, dynamic>);
    });
  }

  /// The server's record of a payment session: paid, failed or still
  /// pending (e.g. while MyPay's payment page is open).
  Future<ApiResult<PaymentAttemptReceipt>> paymentStatus(String sessionId) {
    return _request(() async {
      final res =
          await _dio.get('/payments/verify/${Uri.encodeComponent(sessionId)}');
      final data = Map<String, dynamic>.from(res.data as Map);
      if (data['attempted'] != true) {
        return const PaymentAttemptReceipt(
            attemptId: null, paid: false, status: 'pending');
      }
      return PaymentAttemptReceipt.fromJson(data);
    });
  }

  /// Payment methods the server's payment gateway offers. Empty when no
  /// gateway methods are configured (or the server can't be reached): the
  /// app then opens the hosted card page directly.
  /// Whether the server takes real payments (true), runs the payment
  /// simulator (false), or hasn't said yet (null). Updated by
  /// [getPaymentMethods].
  final ValueNotifier<bool?> livePayments = ValueNotifier<bool?>(null);

  Future<List<PaymentMethodOption>> getPaymentMethods() async {
    if (useMockMode) return const [];
    try {
      final res = await _dio.get('/payments/methods');
      livePayments.value = (res.data as Map)['live'] == true;
      return ((res.data as Map)['methods'] as List? ?? const [])
          .map((m) =>
              PaymentMethodOption.fromJson(Map<String, dynamic>.from(m as Map)))
          .whereType<PaymentMethodOption>()
          .toList();
    } catch (error) {
      debugPrint('Payment methods unavailable: $error');
      return const [];
    }
  }

  /// بيتأكد من نجاح الدفع فعليًا من عند السيرفر (مش بس من إعادة توجيه
  /// الـ WebView، اللي ممكن يتلاعب بيها) قبل ما نأكد الحجز.
  Future<ApiResult<PaymentAttemptReceipt>> verifyPayment(
    String sessionId, {
    required bool paid,
    required double amount,
    required String currencyCode,
  }) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        return PaymentAttemptReceipt(
          attemptId: null,
          paid: paid,
          status: paid ? 'success' : 'failed',
        );
      });
    }
    return _request(() async {
      final res = await _dio.post(
        '/payments/verify/${Uri.encodeComponent(sessionId)}',
        data: {
          'paid': paid,
          'amount': amount,
          'currency': currencyCode.toUpperCase(),
        },
      );
      return PaymentAttemptReceipt.fromJson(
          Map<String, dynamic>.from(res.data as Map));
    });
  }

  // ── Push Notifications (FCM Token) ───────────────────────────────────────

  Future<ApiResult<void>> registerFcmToken(String token) async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
      });
    }
    return _request(() async {
      await _dio.post(
        '/users/fcm-token',
        data: {
          'token': token,
          'platform': kIsWeb
              ? 'web'
              : defaultTargetPlatform == TargetPlatform.iOS
                  ? 'ios'
                  : 'android',
        },
      );
    });
  }

  Future<ApiResult<void>> unregisterFcmToken(String token) {
    if (useMockMode) return Future.value(ApiResult<void>.success());
    return _request(() async {
      await _dio.delete('/users/fcm-token', data: {'token': token});
    });
  }

  Future<ApiResult<List<Map<String, dynamic>>>> getNotifications({
    int limit = 50,
  }) {
    if (useMockMode) {
      return Future.value(ApiResult.success(const <Map<String, dynamic>>[]));
    }
    return _request(() async {
      final response = await _dio.get(
        '/notifications',
        queryParameters: {'limit': limit.clamp(1, 100)},
      );
      final rows = response.data is Map ? response.data['notifications'] : null;
      if (rows is! List) {
        throw const FormatException(
            'Notification response must contain a list');
      }
      return rows
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
    });
  }

  Future<ApiResult<void>> markNotificationRead(int notificationId) {
    if (useMockMode) return Future.value(ApiResult<void>.success());
    return _request(() async {
      await _dio.put('/notifications/$notificationId/read');
    });
  }

  Future<ApiResult<void>> markAllNotificationsRead() {
    if (useMockMode) return Future.value(ApiResult<void>.success());
    return _request(() async {
      await _dio.put('/notifications/read-all');
    });
  }

  // ── Saved user data (favorites, price alerts, settings) ─────────────────
  //
  // These were device-only before. They are stored per account on the server
  // so they follow the user to other devices; the local copy stays as an
  // offline cache.

  /// Saved data lives on the server only for signed-in customers.
  bool get canSyncSavedData =>
      !useMockMode && currentUser != null && currentUser!.role == 'customer';

  List<Map<String, dynamic>> _rows(dynamic data, String key) {
    final rows = data is Map ? data[key] : null;
    if (rows is! List) throw FormatException('Response must contain $key');
    return rows
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  // ── Scoutly AI travel packages ───────────────────────────────────────

  Future<ApiResult<PackageOutcome>> _packageCall(
          String path, Map<String, dynamic> data) =>
      _request(() async {
        final response = await _dio.post(
          path,
          data: data,
          // 409 carries the new prices / unavailable item: read it as data.
          options: Options(
            validateStatus: (status) =>
                status != null && (status < 300 || status == 409),
          ),
        );
        final body = response.data is Map
            ? Map<String, dynamic>.from(response.data as Map)
            : <String, dynamic>{};
        return PackageOutcome(response.statusCode ?? 0, body);
      });

  /// Re-prices a package from live inventory without booking or charging.
  Future<ApiResult<PackageOutcome>> quotePackage(
          TravelPackageProposal proposal) =>
      _packageCall('/packages/quote', {'package': proposal.toJson()});

  /// Books every service of the package with one (simulated) payment.
  Future<ApiResult<PackageOutcome>> confirmPackage(
      Map<String, dynamic> body) async {
    final result = await _packageCall('/packages/confirm', body);
    if (result.data?.ok == true) {
      KeptPayments.instance.used(body['payment_attempt_id'] as int?);
    }
    return result;
  }

  // ── Libyan visa ──────────────────────────────────────────────────────

  Future<ApiResult<List<VisaApplication>>> getVisaApplications() =>
      _request(() async =>
          _rows((await _dio.get('/visa/applications')).data, 'applications')
              .map(VisaApplication.fromJson)
              .toList());

  Future<ApiResult<VisaApplication>> applyForVisa(
          VisaApplicationRequest request) =>
      _request(() async {
        final response =
            await _dio.post('/visa/applications', data: request.toJson());
        return VisaApplication.fromJson(
            Map<String, dynamic>.from(response.data['application'] as Map));
      });

  /// Admin only: every application, pending ones first.
  Future<ApiResult<List<VisaApplication>>> getAdminVisaApplications() =>
      _request(() async => _rows(
              (await _dio.get('/admin/visa-applications')).data, 'applications')
          .map(VisaApplication.fromJson)
          .toList());

  /// Admin only: forward a pending application to the Libyan Ministry.
  Future<ApiResult<VisaApplication>> submitVisaToMinistry(
    int id, {
    String? ministryReference,
  }) =>
      _request(() async {
        final response = await _dio.post(
          '/admin/visa-applications/$id/submit-ministry',
          data: {
            if (ministryReference != null &&
                ministryReference.trim().isNotEmpty)
              'ministry_reference': ministryReference.trim(),
          },
        );
        return VisaApplication.fromJson(
            Map<String, dynamic>.from(response.data['application'] as Map));
      });

  /// The approval document at [path], a visa application's
  /// `approval_document_url`. The path is relative to the API.
  Future<ApiResult<Uint8List>> getVisaDocument(String path) =>
      _request(() async => Uint8List.fromList((await _dio.get<List<int>>(
            // Never another host: the request carries the user's session.
            '/${path.replaceFirst(RegExp(r'^/+'), '')}',
            options: Options(responseType: ResponseType.bytes),
          ))
              .data!));

  /// Admin only: upload Ministry approval document & approve, or reject.
  Future<ApiResult<VisaApplication>> reviewVisaApplication(
    int id, {
    required bool approve,
    String? note,
    String? visaNumber,
    XFile? approvalDocument,
  }) =>
      _request(() async {
        if (!approve) {
          final response = await _dio.post(
            '/admin/visa-applications/$id/reject',
            data: {'note': note ?? ''},
          );
          return VisaApplication.fromJson(
              Map<String, dynamic>.from(response.data['application'] as Map));
        }

        if (approvalDocument != null ||
            (visaNumber != null && visaNumber.trim().isNotEmpty)) {
          final fields = <String, dynamic>{
            if (visaNumber != null && visaNumber.trim().isNotEmpty)
              'visa_number': visaNumber.trim(),
          };
          if (approvalDocument != null) {
            final bytes = await approvalDocument.readAsBytes();
            final name = approvalDocument.name.trim().isNotEmpty
                ? approvalDocument.name.trim()
                : 'visa-approval.jpg';
            final lower = name.toLowerCase();
            final mime = lower.endsWith('.pdf')
                ? 'application/pdf'
                : lower.endsWith('.png')
                    ? 'image/png'
                    : lower.endsWith('.webp')
                        ? 'image/webp'
                        : 'image/jpeg';
            fields['document'] = MultipartFile.fromBytes(
              bytes,
              filename: name,
              contentType: DioMediaType.parse(mime),
            );
          }
          final response = await _dio.post(
            '/admin/visa-applications/$id/approve',
            data: FormData.fromMap(fields),
          );
          return VisaApplication.fromJson(
              Map<String, dynamic>.from(response.data['application'] as Map));
        }

        final response =
            await _dio.post('/admin/visa-applications/$id/approve');
        return VisaApplication.fromJson(
            Map<String, dynamic>.from(response.data['application'] as Map));
      });

  // ── Requests the administrator decides on ────────────────────────────

  Future<ApiResult<List<T>>> _requests<T>(
          String path, T Function(Map<String, dynamic>) read) =>
      _request(() async =>
          _rows((await _dio.get(path)).data, 'requests').map(read).toList());

  Future<ApiResult<void>> _review(
          String path, int id, bool approve, String? note) =>
      _request(() async {
        await _dio.post('$path/$id/${approve ? 'approve' : 'reject'}',
            data: approve ? null : {'note': note ?? ''});
      });

  Future<ApiResult<List<PassportRequest>>> getPassportRequests() =>
      _requests('/passport-requests', PassportRequest.fromJson);

  Future<ApiResult<void>> addPassport({
    required String fullName,
    required String nationality,
    required String passportNumber,
    required DateTime dateOfBirth,
    required DateTime passportExpiry,
    XFile? photo,
  }) =>
      _request(() async {
        await _dio.post(
          '/passport-requests',
          data: FormData.fromMap({
            'full_name': fullName,
            'nationality': nationality,
            'passport_number': passportNumber,
            'date_of_birth': _isoDay(dateOfBirth),
            'passport_expiry': _isoDay(passportExpiry),
            if (photo != null) 'photo': await _profilePhotoPart(photo),
          }),
        );
      });

  Future<ApiResult<List<TripRequest>>> getTripRequests() =>
      _requests('/trip-requests', TripRequest.fromJson);

  /// Asks for a ready-made trip; no passport and no payment.
  Future<ApiResult<void>> requestTrip({
    required String offerId,
    required DateTime startDate,
    required int travelers,
    required String phone,
    String note = '',
  }) =>
      _request(() async {
        await _dio.post('/trip-requests', data: {
          'offer_id': offerId,
          'start_date': _isoDay(startDate),
          'travelers': travelers,
          'phone': phone,
          'note': note,
        });
      });

  /// Admin only: how many requests wait for a decision.
  Future<ApiResult<int>> getPendingRequestCount() => _request(() async {
        final data = (await _dio.get('/admin/requests/pending')).data as Map;
        return data.values.fold<int>(0, (sum, n) => sum + (n as num).toInt());
      });

  Future<ApiResult<List<PassportRequest>>> getAdminPassportRequests() =>
      _requests('/admin/passport-requests', PassportRequest.fromJson);

  Future<ApiResult<Uint8List>> getPassportPhoto(int id) =>
      _request(() async => Uint8List.fromList((await _dio.get<List<int>>(
            '/admin/passport-requests/$id/photo',
            options: Options(responseType: ResponseType.bytes),
          ))
              .data!));

  Future<ApiResult<void>> reviewPassportRequest(int id,
          {required bool approve, String? note}) =>
      _review('/admin/passport-requests', id, approve, note);

  Future<ApiResult<List<TripRequest>>> getAdminTripRequests() =>
      _requests('/admin/trip-requests', TripRequest.fromJson);

  Future<ApiResult<void>> reviewTripRequest(int id,
          {required bool approve, String? note}) =>
      _review('/admin/trip-requests', id, approve, note);

  static String _isoDay(DateTime date) =>
      date.toIso8601String().substring(0, 10);

  Future<ApiResult<List<Map<String, dynamic>>>> getFavorites() => _request(
      () async => _rows((await _dio.get('/favorites')).data, 'favorites'));

  Future<ApiResult<void>> saveFavorite(Map<String, dynamic> favorite) =>
      _request(() async {
        await _dio.post('/favorites', data: favorite);
      });

  Future<ApiResult<void>> removeFavorite(String id) => _request(() async {
        await _dio.delete('/favorites', queryParameters: {'id': id});
      });

  Future<ApiResult<List<Map<String, dynamic>>>> getPriceAlerts() =>
      _request(() async =>
          _rows((await _dio.get('/price-alerts')).data, 'price_alerts'));

  Future<ApiResult<Map<String, dynamic>>> savePriceAlert({
    required String originCode,
    required String destinationCode,
    required DateTime departureDate,
    required double referencePriceUsd,
  }) =>
      _request(() async {
        final response = await _dio.post('/price-alerts', data: {
          'origin_code': originCode,
          'destination_code': destinationCode,
          'departure_date': '${departureDate.year.toString().padLeft(4, '0')}-'
              '${departureDate.month.toString().padLeft(2, '0')}-'
              '${departureDate.day.toString().padLeft(2, '0')}',
          'reference_price_usd': referencePriceUsd,
        });
        return Map<String, dynamic>.from(
            (response.data as Map)['price_alert'] as Map);
      });

  Future<ApiResult<void>> updatePriceAlertPrice(
          String id, double referencePriceUsd) =>
      _request(() async {
        await _dio.patch('/price-alerts/${Uri.encodeComponent(id)}',
            data: {'reference_price_usd': referencePriceUsd});
      });

  Future<ApiResult<void>> removePriceAlert(String id) => _request(() async {
        await _dio.delete('/price-alerts/${Uri.encodeComponent(id)}');
      });

  Future<ApiResult<Map<String, dynamic>>> getUserSettings() =>
      _request(() async {
        final data = (await _dio.get('/settings')).data;
        final settings = data is Map ? data['settings'] : null;
        return settings is Map
            ? Map<String, dynamic>.from(settings)
            : <String, dynamic>{};
      });

  Future<ApiResult<void>> saveUserSettings(Map<String, Object> changes) =>
      _request(() async {
        await _dio.put('/settings', data: changes);
      });

  // ── AI Chatbot (Python Service) ──────────────────────────────────────────

  Future<ApiResult<String>> sendChatMessage({
    required String message,
    required String sessionId,
    required String language,
    required String requestId,
    bool locationRequested = false,
    Map<String, Object?>? currentLocation,
    CancelToken? cancelToken,
    void Function(String delta)? onChunk,
    void Function(Map<String, dynamic> travelPackage)? onPackage,
    void Function(Map<String, dynamic> plan)? onItinerary,
  }) async {
    return _request(() async {
      final res = await _dio.post<ResponseBody>(
        '/ai/chat',
        data: {
          'message': message,
          'session_id': sessionId,
          'language': language,
          'request_id': requestId,
          if (locationRequested) 'location_requested': true,
          if (currentLocation != null) 'current_location': currentLocation,
        },
        options: Options(
          responseType: ResponseType.stream,
          headers: {'Accept': 'text/event-stream, application/json'},
          receiveTimeout: const Duration(seconds: 150),
          sendTimeout: const Duration(seconds: 20),
        ),
        cancelToken: cancelToken,
      );
      final body = res.data;
      if (body == null) {
        throw const FormatException(
            'Scoutly returned an empty response stream');
      }

      final reply = StringBuffer();
      var event = '';
      final data = StringBuffer();
      var completed = false;
      String? streamError;

      void dispatchEvent() {
        if (data.isEmpty) return;
        final payload = jsonDecode(data.toString());
        if (payload is Map<String, dynamic>) {
          if (event == 'token' && payload['text'] is String) {
            final delta = payload['text'] as String;
            reply.write(delta);
            onChunk?.call(delta);
          } else if (event == 'package') {
            onPackage?.call(payload);
          } else if (event == 'itinerary') {
            onItinerary?.call(payload);
          } else if (event == 'error' && payload['message'] is String) {
            streamError = payload['message'] as String;
          } else if (event == 'done') {
            completed = true;
          }
        }
        event = '';
        data.clear();
      }

      await for (final line in body.stream
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        if (line.isEmpty) {
          dispatchEvent();
        } else if (line.startsWith('event:')) {
          event = line.substring(6).trim();
        } else if (line.startsWith('data:')) {
          if (data.isNotEmpty) data.write('\n');
          data.write(line.substring(5).trimLeft());
        }
      }
      dispatchEvent();

      if (streamError != null) {
        throw Exception(streamError);
      }
      if (!completed) {
        throw const FormatException(
            'Scoutly ended the response before it was complete');
      }
      return reply.toString();
    });
  }

  Future<ApiResult<void>> cancelChatMessage({
    required String sessionId,
    required String requestId,
  }) async {
    return _request(() async {
      await _dio.post(
        '/ai/chat/cancel',
        data: {'session_id': sessionId, 'request_id': requestId},
      );
    });
  }

  // ── Offers / Travel Packages ─────────────────────────────────────────────
  // دي نقطة الربط مع لوحة تحكم الأدمن (Dashboard): أي عرض يتضاف/يتعدّل من
  // جوه الداشبورد هيوصل هنا تلقائيًا لما useMockMode = false ويتحدد
  // الـ endpoint الحقيقي (GET /offers من نفس الـ Laravel API). التطبيق مش
  // محتاج يتغيّر خالص وقتها — بس السطر ده.

  Future<ApiResult<List<TravelPackage>>> getOffers() async {
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        return MockDataService.packages();
      });
    }
    final partnerPackages = (await _loadPartnerInventory('package'))
        .map(TravelPackage.fromJson)
        .toList();
    return _request(() async {
      final res = await _dio.get('/offers');
      final offers = (res.data['offers'] as List)
          .map((o) => TravelPackage.fromJson(o as Map<String, dynamic>))
          .toList();
      return [...partnerPackages, ...offers];
    });
  }

  Future<ApiResult<AdminDashboardData>> getAdminDashboard() {
    return _request(() async {
      final response = await _dio.get('/admin/dashboard');
      return AdminDashboardData.fromJson(response.data as Map<String, dynamic>);
    });
  }

  Future<ApiResult<AdminAttractionPopularity>> getAdminAttractionPopularity() {
    return _request(() async {
      final response = await _dio.get('/admin/attractions/popularity');
      return AdminAttractionPopularity.fromJson(
          response.data as Map<String, dynamic>);
    });
  }

  Future<ApiResult<List<AdminReservation>>> getAdminReservations() {
    return _request(() async {
      final response = await _dio.get('/admin/reservations');
      return (response.data['reservations'] as List)
          .map(
              (item) => AdminReservation.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<List<AdminCustomer>>> getAdminCustomers() {
    return _request(() async {
      final response = await _dio.get('/admin/customers');
      return (response.data['customers'] as List)
          .map((item) => AdminCustomer.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<OfferBookingRequest>> createOfferBookingRequest({
    required String offerId,
    required DateTime preferredTravelDate,
    required int travelers,
    String customerNote = '',
  }) =>
      _request(() async {
        final response = await _dio.post('/offer-booking-requests', data: {
          'offer_id': offerId,
          'preferred_travel_date':
              '${preferredTravelDate.year.toString().padLeft(4, '0')}-'
                  '${preferredTravelDate.month.toString().padLeft(2, '0')}-'
                  '${preferredTravelDate.day.toString().padLeft(2, '0')}',
          'travelers': travelers,
          'customer_note': customerNote.trim(),
        });
        return OfferBookingRequest.fromJson(
            Map<String, dynamic>.from(response.data['request'] as Map));
      });

  Future<ApiResult<List<OfferBookingRequest>>> getMyOfferBookingRequests() =>
      _request(() async => (await _dio.get('/offer-booking-requests'))
          .data['requests']
          .map<OfferBookingRequest>((item) => OfferBookingRequest.fromJson(
              Map<String, dynamic>.from(item as Map)))
          .toList());

  Future<ApiResult<List<OfferBookingRequest>>> getAdminOfferBookingRequests() =>
      _request(() async => (await _dio.get('/admin/offer-booking-requests'))
          .data['requests']
          .map<OfferBookingRequest>((item) => OfferBookingRequest.fromJson(
              Map<String, dynamic>.from(item as Map)))
          .toList());

  Future<ApiResult<void>> reviewOfferBookingRequest({
    required int requestId,
    required String status,
    double? confirmedPriceUsd,
    String adminNote = '',
  }) =>
      _request(() async {
        await _dio.put('/admin/offer-booking-requests/$requestId', data: {
          'status': status,
          if (confirmedPriceUsd != null)
            'confirmed_price_usd': confirmedPriceUsd,
          'admin_note': adminNote.trim(),
        });
      });

  Future<ApiResult<List<AdminPartner>>> getAdminPartners() {
    return _request(() async {
      final response = await _dio.get('/admin/partners');
      return (response.data['partners'] as List)
          .map((item) => AdminPartner.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<List<LegacyAttractionPartner>>>
      getAdminLegacyAttractionPartners() {
    return _request(() async {
      final response = await _dio.get('/admin/partners/legacy-attractions');
      return (response.data['partners'] as List)
          .map((item) => LegacyAttractionPartner.fromJson(
              Map<String, dynamic>.from(item as Map)))
          .toList();
    });
  }

  Future<ApiResult<void>> reviewAndRetireLegacyAttractionPartner({
    required int id,
    required List<Map<String, dynamic>> listingDecisions,
  }) {
    return _request(() async {
      await _dio.post(
        '/admin/partners/$id/attraction-review',
        data: {
          'approved': true,
          'listings': listingDecisions,
        },
      );
    });
  }

  Future<ApiResult<void>> addAdminPartner({
    required String name,
    required String email,
    required String serviceType,
  }) {
    return _request(() async {
      await _dio.post('/admin/partners', data: {
        'name': name,
        'email': email,
        'service_type': serviceType,
      });
    });
  }

  Future<ApiResult<void>> disableAdminPartner(int id) {
    return _request(() async {
      await _dio.delete('/admin/partners/$id');
    });
  }

  Future<ApiResult<void>> activateAdminPartner(int id) {
    return _request(() async {
      await _dio.post('/admin/partners/$id/activate');
    });
  }

  Future<ApiResult<List<TravelPackage>>> getAdminOffers() {
    return _request(() async {
      final response = await _dio.get('/admin/offers');
      return (response.data['offers'] as List)
          .map((item) => TravelPackage.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<List<FlightModel>>> getAdminFlightListings() {
    return _request(() async {
      final response = await _dio.get('/admin/flight-listings');
      return (response.data['flights'] as List)
          .whereType<Map>()
          .map((item) => FlightModel.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    });
  }

  Future<ApiResult<void>> saveAdminOffer(
    TravelPackage offer, {
    String? id,
  }) {
    return _request(() async {
      if (id == null || id.isEmpty) {
        await _dio.post('/admin/offers', data: offer.toJson());
      } else {
        await _dio.put('/admin/offers/$id', data: offer.toJson());
      }
    });
  }

  Future<ApiResult<void>> deleteAdminOffer(String id) {
    return _request(() async {
      await _dio.delete('/admin/offers/$id');
    });
  }

  /// What the home screen's announcement board shows now.
  Future<ApiResult<List<Announcement>>> getAnnouncements() =>
      _announcements('/announcements');

  Future<ApiResult<List<Announcement>>> getAdminAnnouncements() =>
      _announcements('/admin/announcements');

  Future<ApiResult<List<Announcement>>> _announcements(String path) {
    return _request(() async {
      final response = await _dio.get(path);
      return (response.data['announcements'] as List)
          .map((item) => Announcement.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  /// Adds the announcement, or replaces the one with its id.
  Future<ApiResult<void>> saveAdminAnnouncement(Announcement announcement) {
    return _request(() async {
      final data = announcement.toJson();
      if (announcement.id.isEmpty) {
        await _dio.post('/admin/announcements', data: data);
      } else {
        await _dio.put('/admin/announcements/${announcement.id}', data: data);
      }
    });
  }

  /// Stores a picture for an announcement; returns its address on the server.
  Future<ApiResult<String>> uploadAnnouncementImage(XFile photo) {
    return _request(() async {
      final response = await _dio.post(
        '/admin/announcement-images',
        data: FormData.fromMap({'image': await _profilePhotoPart(photo)}),
      );
      return response.data['image_url'] as String;
    });
  }

  /// A full link for an address on our server (`/api/...`); others unchanged.
  static String absoluteUrl(String url) => url.startsWith('/')
      ? Uri.base.resolve(baseUrl).resolve(url).toString()
      : url;

  Future<ApiResult<void>> deleteAdminAnnouncement(String id) {
    return _request(() async {
      await _dio.delete('/admin/announcements/$id');
    });
  }

  Future<ApiResult<List<AttractionModel>>> getAdminMonuments() {
    return _request(() async {
      final response = await _dio.get('/admin/monuments');
      return (response.data['monuments'] as List)
          .map((item) => AttractionModel.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<void>> saveAdminMonument(
    AttractionModel monument, {
    String? id,
  }) {
    return _request(() async {
      if (id == null || id.isEmpty) {
        await _dio.post('/admin/monuments', data: monument.toJson());
      } else {
        await _dio.put('/admin/monuments/$id', data: monument.toJson());
      }
    });
  }

  Future<ApiResult<void>> deleteAdminMonument(String id) {
    return _request(() async {
      await _dio.delete('/admin/monuments/$id');
    });
  }

  Future<ApiResult<PartnerDashboardData>> getPartnerDashboard() {
    return _request(() async {
      final response = await _dio.get('/partner/dashboard');
      return PartnerDashboardData.fromJson(
          response.data as Map<String, dynamic>);
    });
  }

  /// The driver a taxi partner assigned to one of its rides.
  Future<ApiResult<Map<String, dynamic>>> getTransferDriver(int transferId) {
    return _request(() async {
      final response = await _dio.get('/partner/transfers/$transferId/driver');
      return Map<String, dynamic>.from(response.data['driver'] as Map);
    });
  }

  /// Assigns (or, with an empty name, clears) the driver of a taxi ride.
  Future<ApiResult<void>> assignTransferDriver(
    int transferId, {
    required String driverName,
    required String driverPhone,
    required String vehiclePlate,
    required String vehicleColor,
    String driverPhotoUrl = '',
  }) {
    return _request(() async {
      await _dio.put('/partner/transfers/$transferId/driver', data: {
        'driver_name': driverName,
        'driver_phone': driverPhone,
        'driver_photo_url': driverPhotoUrl,
        'vehicle_plate': vehiclePlate,
        'vehicle_color': vehicleColor,
      });
    });
  }

  Future<ApiResult<List<PartnerReservation>>> getPartnerReservations() {
    return _request(() async {
      final response = await _dio.get('/partner/reservations');
      return (response.data['reservations'] as List)
          .map((item) =>
              PartnerReservation.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<List<AdminCustomer>>> getPartnerCustomers() {
    return _request(() async {
      final response = await _dio.get('/partner/customers');
      return (response.data['customers'] as List)
          .map((item) => AdminCustomer.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<List<PartnerListing>>> getPartnerListings() {
    return _request(() async {
      final response = await _dio.get('/partner/listings');
      return (response.data['listings'] as List)
          .map((item) => PartnerListing.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<ApiResult<PartnerListing>> savePartnerListing(PartnerListing listing) {
    return _request(() async {
      final data = listing.toJson();
      final response = listing.id == null
          ? await _dio.post('/partner/listings', data: data)
          : await _dio.put('/partner/listings/${listing.id}', data: data);
      return PartnerListing.fromJson(
          response.data['listing'] as Map<String, dynamic>);
    });
  }

  Future<ApiResult<String>> uploadPartnerHotelImage({
    required Uint8List bytes,
    required String filename,
  }) {
    return _request(() async {
      final response = await _dio.post(
        '/partner/hotel-images',
        data: FormData.fromMap({
          'image': MultipartFile.fromBytes(bytes, filename: filename),
        }),
      );
      final imageUrl = response.data['image_url'] as String;
      return Uri.parse(baseUrl).resolve(imageUrl).toString();
    });
  }

  /// Uploads a car photo for a partner listing; returns its public URL.
  Future<ApiResult<String>> uploadPartnerCarImage({
    required Uint8List bytes,
    required String filename,
  }) {
    return _request(() async {
      final response = await _dio.post(
        '/partner/car-images',
        data: FormData.fromMap({
          'image': MultipartFile.fromBytes(bytes, filename: filename),
        }),
      );
      final imageUrl = response.data['image_url'] as String;
      return Uri.parse(baseUrl).resolve(imageUrl).toString();
    });
  }

  Future<ApiResult<void>> setPartnerListingActive(
      PartnerListing listing, bool active) {
    return _request(() async {
      await _dio.put('/partner/listings/${listing.id}', data: {
        ...listing.toJson(),
        'active': active,
      });
    });
  }

  Future<List<Map<String, dynamic>>> _loadPartnerInventory(
    String type, {
    String? city,
    bool rethrowOnFailure = false,
  }) async {
    try {
      final response = await _dio.get(
        '/inventory/$type',
        queryParameters: {
          if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        },
      );
      return (response.data['items'] as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } on DioException catch (error) {
      debugPrint('Partner $type inventory unavailable: ${error.message}');
      if (rethrowOnFailure) rethrow;
      return [];
    }
  }

  // Search requests go through Scoutly's backend so provider credentials stay
  // server-side and provider responses use the app's existing model contracts.

  Future<AirportSearchResult> searchAirportDirectory(String query) async {
    final response = await _dio.get(
      '/airports/search',
      queryParameters: {'query': query.trim()},
    );
    return AirportSearchResult.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<List<AirportOption>> searchAirports(String query) async {
    final result = await searchAirportDirectory(query);
    return result.airports;
  }

  Future<List<FlightModel>> searchFlights({
    required String originCode,
    required String destinationCode,
    String? originCity,
    String? destinationCity,
    required DateTime departureDate,
    DateTime? returnDate,
    bool isRoundTrip = false,
    int adults = 1,
    String seatClass = 'economy',
    List<DateTime> flexibleDepartureMonths = const [],
    int flexibleTripDurationDays = 7,
    bool flexibleWeekendsOnly = false,
    void Function(List<String> warnings)? onWarnings,
  }) async {
    if (useMockMode) {
      onWarnings?.call(const []);
      await Future.delayed(_mockDelay);
      if (flexibleDepartureMonths.isNotEmpty) {
        final now = DateTime.now();
        final months = flexibleDepartureMonths.toSet().toList()
          ..sort((a, b) => a.compareTo(b));
        return months
            .map((month) {
              final firstDay = DateTime(month.year, month.month, 1);
              final sampleDate = firstDay.isBefore(
                DateTime(now.year, now.month, now.day),
              )
                  ? DateTime(now.year, now.month, now.day)
                  : firstDay;
              return MockDataService.flights(
                origin: originCode,
                destination: destinationCode,
                originCity: originCity,
                destinationCity: destinationCity,
                departureDate: sampleDate,
              );
            })
            .expand((flights) => flights)
            .toList();
      }
      return MockDataService.flights(
        origin: originCode,
        destination: destinationCode,
        originCity: originCity,
        destinationCity: destinationCity,
        departureDate: departureDate,
      );
    }
    final flexibleMonths = flexibleDepartureMonths
        .map((month) =>
            '${month.year.toString().padLeft(4, '0')}-${month.month.toString().padLeft(2, '0')}')
        .toSet()
        .toList()
      ..sort();
    final isFlexible = flexibleMonths.isNotEmpty;
    final res = await _dio.get(
      isFlexible ? '/flights/search/flexible' : '/flights/search',
      queryParameters: {
        'origin': originCode,
        'destination': destinationCode,
        'trip_type': isRoundTrip ? 'round_trip' : 'one_way',
        'adults': adults,
        'seat_class': seatClass,
        if (isFlexible) 'months': flexibleMonths.join(','),
        if (isFlexible) 'trip_duration_days': flexibleTripDurationDays,
        if (isFlexible) 'weekends_only': flexibleWeekendsOnly,
        if (!isFlexible) 'departure_date': _formatDate(departureDate),
        if (!isFlexible && returnDate != null)
          'return_date': _formatDate(returnDate),
      },
      options: isFlexible
          ? Options(receiveTimeout: const Duration(seconds: 150))
          : null,
    );
    final payload = res.data;
    if (payload is! Map || payload['flights'] is! List) {
      throw const FormatException('Invalid flight search response');
    }
    final rawWarnings = payload['warnings'];
    onWarnings?.call(rawWarnings is List
        ? rawWarnings
            .map((warning) => warning.toString().trim())
            .where((warning) => warning.isNotEmpty)
            .toList(growable: false)
        : const []);
    final flights = <FlightModel>[];
    for (final value in payload['flights'] as List) {
      if (value is! Map) continue;
      final json = Map<String, dynamic>.from(value);
      if (!_isUsableFlight(json)) continue;
      flights.add(FlightModel.fromJson(json));
    }
    return flights;
  }

  static bool _isUsableFlight(Map<String, dynamic> json) {
    final origin = (json['origin_code'] ?? '').toString().trim();
    final destination = (json['destination_code'] ?? '').toString().trim();
    final departure =
        DateTime.tryParse((json['departure_time'] ?? '').toString());
    final arrival = DateTime.tryParse((json['arrival_time'] ?? '').toString());
    final rawPrice = json['economy_price'];
    final price = rawPrice is num
        ? rawPrice.toDouble()
        : double.tryParse((rawPrice ?? '').toString());
    return origin.isNotEmpty &&
        destination.isNotEmpty &&
        departure != null &&
        arrival != null &&
        price != null &&
        price.isFinite &&
        price >= 0;
  }

  Future<ApiResult<FlightSeatMap>> getFlightSeatMap(String flightId) {
    return _request(() async {
      final response = await _dio.get('/flights/$flightId/seats');
      return FlightSeatMap.fromJson(
          Map<String, dynamic>.from(response.data as Map));
    });
  }

  Future<ApiResult<Set<String>>> getOccupiedFlightSeats(
    String flightId,
  ) {
    return _request(() async {
      final response = await _dio.get('/flights/$flightId/seats');
      final seats = response.data['occupied_seats'];
      if (seats is! List) {
        throw const FormatException('Invalid flight seat response');
      }
      return seats.map((seat) => seat.toString()).toSet();
    });
  }

  Future<ApiResult<Set<String>>> reserveFlightSeats({
    required String flightId,
    required List<String> seats,
  }) {
    return _request(() async {
      final response = await _dio.post(
        '/flights/$flightId/seats/reserve',
        data: {'seats': seats},
      );
      final occupiedSeats = response.data['occupied_seats'];
      if (occupiedSeats is! List) {
        throw const FormatException('Invalid flight seat reservation response');
      }
      return occupiedSeats.map((seat) => seat.toString()).toSet();
    });
  }

  Future<ApiResult<void>> releaseFlightSeatReservation(String flightId) {
    return _request(() async {
      await _dio.delete('/flights/$flightId/seats/reserve');
    });
  }

  Future<ApiResult<FlightBookingConfirmation>> confirmFlightBooking({
    required String flightId,
    required List<String> seats,
    required String seatClass,
    DateTime? returnDate,
    List<String> extras = const [],
    int? paymentAttemptId,
    String? packageOfferId,
    String bookingCurrencyCode = 'USD',
    double? bookingDisplayAmount,
    List<Map<String, Object?>> passengers = const [],
  }) async {
    final result = await _request(() async {
      final response = await _dio.post(
        '/bookings/confirm',
        data: {
          if (passengers.isNotEmpty) 'passengers': passengers,
          'flight_id': flightId,
          'seats': seats,
          'seat_class': seatClass,
          'extras': extras,
          'booking_currency': bookingCurrencyCode.toUpperCase(),
          if (bookingDisplayAmount != null)
            'booking_display_amount': bookingDisplayAmount,
          if (packageOfferId != null && packageOfferId.isNotEmpty)
            'offer_id': packageOfferId,
          if (paymentAttemptId != null) 'payment_attempt_id': paymentAttemptId,
          if (returnDate != null)
            'return_date': returnDate.toUtc().toIso8601String(),
        },
      );
      return FlightBookingConfirmation.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    });
    if (result.isSuccess) {
      flightTripsRevision.value++;
      KeptPayments.instance.used(paymentAttemptId);
    }
    return result;
  }

  Future<ApiResult<TransferModel>> createTransferBooking(
    TransferModel transfer, {
    required int passengers,
    required String referenceId,
    int? paymentAttemptId,
  }) async {
    final result = await _request(() async {
      final res = await _dio.post(
        '/transfers',
        data: {
          'provider_name': transfer.providerName,
          'vehicle_type': transfer.vehicleType,
          'pickup_location': transfer.pickupLocation,
          'dropoff_location': transfer.dropoffLocation,
          'pickup_time': transfer.pickupTime?.toUtc().toIso8601String(),
          'duration_minutes': transfer.durationMinutes,
          'price': transfer.priceUSD,
          'passengers': passengers,
          'reference_id': referenceId,
          'status': 'confirmed',
          'partner_listing_id': transfer.partnerListingId,
          if (transfer.hasRoutePoints) ...{
            'pickup_lat': transfer.pickupLat,
            'pickup_lng': transfer.pickupLng,
            'dropoff_lat': transfer.dropoffLat,
            'dropoff_lng': transfer.dropoffLng,
          },
          if (paymentAttemptId != null) 'payment_attempt_id': paymentAttemptId,
        },
      );

      return TransferModel.fromJson(
        res.data['transfer'] as Map<String, dynamic>,
      );
    });
    if (result.isSuccess) {
      transfersRevision.value++;
      KeptPayments.instance.used(paymentAttemptId);
    }
    return result;
  }

  Future<ApiResult<List<TransferModel>>> getMyTransfers() async {
    if (await _getToken() == null) {
      return ApiResult.success(const []);
    }
    if (useMockMode) {
      return ApiResult.success(const []);
    }
    return _request(() async {
      final res = await _dio.get('/transfers');
      final rows = res.data['transfers'];
      if (rows is! List) {
        throw const FormatException('Transfer response must contain a list');
      }
      return rows
          .whereType<Map>()
          .map((row) => TransferModel.fromJson(Map<String, dynamic>.from(row)))
          .toList(growable: false);
    });
  }

  Future<ApiResult<bool>> checkTransferAvailability({
    required DateTime pickupTime,
    required int durationMinutes,
  }) async {
    return _request(() async {
      final response = await _dio.get(
        '/transfers/availability',
        queryParameters: {
          'pickup_time': pickupTime.toUtc().toIso8601String(),
          'duration_minutes': durationMinutes,
        },
      );
      return response.data['available'] == true;
    });
  }

  Future<List<HotelModel>> searchHotels({
    required String city,
    String? destinationCode,
    String? countryCode,
    String? placeId,
    double? latitude,
    double? longitude,
    DateTime? checkIn,
    DateTime? checkOut,
    int rooms = 1,
    int guests = 2,
    String currency = 'USD',
    double? priceMin,
    double? priceMax,
    double? ratingMin,
    List<String> amenities = const [],
    String? roomType,
    List<String> preferences = const [],
    void Function(List<String> warnings)? onWarnings,
    void Function(String status, String reason)? onStatus,
  }) async {
    final normalizedCurrency = currency.trim().toUpperCase();
    if (!const {'USD', 'EUR', 'GBP', 'LYD'}.contains(normalizedCurrency)) {
      throw ArgumentError.value(
          currency, 'currency', 'Only USD, EUR, GBP, and LYD are supported');
    }
    if (useMockMode) {
      await Future.delayed(_mockDelay);
      return MockDataService.hotels(city: city);
    }
    print('hotels/search baseUrl=$baseUrl currency=$normalizedCurrency '
        'price_min=$priceMin price_max=$priceMax city=$city');
    final res = await _dio.get(
      '/hotels/search',
      queryParameters: {
        'city': city,
        if (destinationCode != null && destinationCode.trim().isNotEmpty)
          'destination_code': destinationCode.trim(),
        if (countryCode != null && countryCode.trim().isNotEmpty)
          'country_code': countryCode.trim().toUpperCase(),
        if (placeId != null && placeId.trim().isNotEmpty)
          'place_id': placeId.trim(),
        if (latitude != null && longitude != null) 'lat': latitude,
        if (latitude != null && longitude != null) 'lon': longitude,
        if (checkIn != null) 'check_in': _formatDate(checkIn),
        if (checkOut != null) 'check_out': _formatDate(checkOut),
        'rooms': rooms,
        'guests': guests,
        'currency': normalizedCurrency,
        if (priceMin != null) 'price_min': priceMin,
        if (priceMax != null) 'price_max': priceMax,
        if (ratingMin != null) 'rating_min': ratingMin,
        if (amenities.isNotEmpty) 'amenities': amenities.join(','),
        if (roomType != null && roomType.trim().isNotEmpty)
          'room_type': roomType.trim(),
        if (preferences.isNotEmpty) 'preferences': preferences.join(','),
      },
    );
    print('hotels/search uri=' + res.requestOptions.uri.toString());
    final payload = res.data;
    if (payload is! Map || payload['hotels'] is! List) {
      throw const FormatException('Invalid hotel search response');
    }
    final rawWarnings = payload['warnings'];
    onWarnings?.call(rawWarnings is List
        ? rawWarnings
            .map((warning) => warning.toString().trim())
            .where((warning) => warning.isNotEmpty)
            .toList(growable: false)
        : const []);
    final rawStatus = payload['status']?.toString().trim();
    final rawReason = payload['reason']?.toString().trim();
    onStatus?.call(
      rawStatus == null || rawStatus.isEmpty ? 'unknown' : rawStatus,
      rawReason ?? '',
    );
    final byId = <String, HotelModel>{};
    for (final value in payload['hotels'] as List) {
      if (value is! Map) continue;
      final hotel = HotelModel.fromJson(Map<String, dynamic>.from(value));
      if (hotel.id.isNotEmpty) byId.putIfAbsent(hotel.id, () => hotel);
    }
    return byId.values.toList(growable: false);
  }

  Future<List<HotelDestinationSuggestion>> suggestHotelDestinations(
    String query, {
    String languageCode = 'en',
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (normalized.length < 2) return const [];

    if (useMockMode) {
      return HotelDestinationSuggestion.popularMatches(normalized);
    }

    try {
      final response = await _dio.get(
        '/hotels/destinations/suggest',
        queryParameters: {
          'q': normalized,
          'language': languageCode.toLowerCase().startsWith('ar') ? 'ar' : 'en',
        },
        cancelToken: cancelToken,
      );
      final payload = response.data;
      final rawSuggestions = payload is Map ? payload['suggestions'] : null;
      if (rawSuggestions is! List) {
        throw const FormatException('Invalid destination suggestions response');
      }
      final suggestions = <HotelDestinationSuggestion>[];
      for (final raw in rawSuggestions) {
        if (raw is! Map) continue;
        try {
          suggestions.add(
            HotelDestinationSuggestion.fromJson(
              Map<String, dynamic>.from(raw),
            ),
          );
        } on FormatException {
          continue;
        }
      }
      if (suggestions.isNotEmpty) return suggestions;
      return const [];
    } catch (_) {
      rethrow;
    }
  }

  Future<List<HotelModel>> nearbyHotels({
    required double lat,
    required double lng,
    double radiusMeters = 50000,
  }) async {
    if (useMockMode) {
      await Future.delayed(_mockDelay);
      return hotelsWithinRadius(
        hotels: MockDataService.hotels(city: 'Tripoli'),
        latitude: lat,
        longitude: lng,
        radiusMeters: radiusMeters,
      );
    }
    try {
      final res = await _dio.get(
        '/hotels/nearby',
        queryParameters: {
          'lat': lat,
          'lon': lng,
          'lng': lng,
          'radius': radiusMeters,
        },
      );
      final hotels = (res.data['hotels'] as List)
          .map((h) => HotelModel.fromJson(h as Map<String, dynamic>))
          .toList();
      return hotelsWithinRadius(
        hotels: hotels,
        latitude: lat,
        longitude: lng,
        radiusMeters: radiusMeters,
      );
    } on DioException catch (error) {
      debugPrint('Nearby hotel search unavailable, using partner inventory: '
          '${error.message}');
      return hotelsWithinRadius(
        hotels: (await _loadPartnerInventory('hotel', rethrowOnFailure: true))
            .map(HotelModel.fromJson)
            .toList(),
        latitude: lat,
        longitude: lng,
        radiusMeters: radiusMeters,
      );
    }
  }

  Future<List<CarModel>> searchCars({
    required String city,
    DateTime? pickupDate,
    DateTime? returnDate,
    String? carType,
  }) async {
    if (useMockMode) {
      await Future.delayed(_mockDelay);
      var results = MockDataService.cars(city: city);
      if (carType != null && carType != 'all') {
        results = results.where((c) => c.type == carType).toList();
      }

      return results;
    }
    final partnerCars = (await _loadPartnerInventory(
      'car',
      city: city,
      rethrowOnFailure: true,
    ))
        .map(CarModel.fromJson)
        .where((car) =>
            car.availableVehicles > 0 &&
            (carType == null || carType == 'all' || car.type == carType))
        .toList();
    return partnerCars;
  }

  Future<List<String>> searchCarLocations(String query) async {
    final normalized = query.trim();
    if (normalized.length < 2) return const [];
    if (useMockMode) {
      return MockDataService.cars()
          .map((car) => car.pickupLocation)
          .where((location) =>
              location.toLowerCase().contains(normalized.toLowerCase()))
          .toSet()
          .take(12)
          .toList();
    }
    try {
      final response = await _dio.get(
        '/cars/locations',
        queryParameters: {'query': normalized},
      );
      final remote = (response.data['suggestions'] as List? ?? const [])
          .map((value) => value.toString());
      return remote.take(12).toList();
    } on DioException catch (error) {
      debugPrint('Car location suggestions unavailable: ${error.message}');
      final partnerCars = (await _loadPartnerInventory('car'))
          .map(CarModel.fromJson)
          .map((car) => car.pickupLocation)
          .where((location) =>
              location.toLowerCase().contains(normalized.toLowerCase()))
          .toSet();
      return partnerCars.take(12).toList();
    }
  }

  Future<List<CarModel>> nearbyCars({
    required double lat,
    required double lng,
    double radiusMeters = 50000,
    String? carType,
  }) async {
    List<CarModel> filterType(Iterable<CarModel> cars) => cars
        .where((car) =>
            car.availableVehicles > 0 &&
            (carType == null || carType == 'all' || car.type == carType))
        .toList();
    if (useMockMode) {
      await Future.delayed(_mockDelay);
      return carsWithinRadius(
        cars: filterType(MockDataService.cars(city: 'Tripoli')),
        latitude: lat,
        longitude: lng,
        radiusMeters: radiusMeters,
      );
    }
    try {
      final response = await _dio.get(
        '/cars/nearby',
        queryParameters: {
          'lat': lat,
          'lng': lng,
          'radius': radiusMeters,
          if (carType != null) 'car_type': carType,
        },
      );
      final cars = (response.data['cars'] as List)
          .map((item) => CarModel.fromJson(item as Map<String, dynamic>));
      return carsWithinRadius(
        cars: cars,
        latitude: lat,
        longitude: lng,
        radiusMeters: radiusMeters,
      );
    } on DioException catch (error) {
      debugPrint('Nearby car API unavailable: ${error.message}');
      final partnerCars =
          (await _loadPartnerInventory('car')).map(CarModel.fromJson);
      return carsWithinRadius(
        cars: filterType(partnerCars),
        latitude: lat,
        longitude: lng,
        radiusMeters: radiusMeters,
      );
    }
  }

  Future<List<TransferModel>> searchTransfers({
    required String from,
    required String to,
    DateTime? date,
    int passengers = 1,
  }) async {
    if (useMockMode) {
      await Future.delayed(_mockDelay);
      final results = MockDataService.transfers();
      results.sort((a, b) => a.priceUSD.compareTo(b.priceUSD));
      return results;
    }
    final partnerTransfers =
        (await _loadPartnerInventory('transfer', city: from))
            .map(TransferModel.fromJson)
            .where((transfer) =>
                _samePlace(transfer.city ?? transfer.pickupLocation, from) &&
                (transfer.maxPassengers == null ||
                    transfer.maxPassengers! >= passengers) &&
                (date == null ||
                    transfer.pickupTime == null ||
                    (transfer.pickupTime!.year == date.year &&
                        transfer.pickupTime!.month == date.month &&
                        transfer.pickupTime!.day == date.day)))
            .toList();
    partnerTransfers.sort((a, b) => a.priceUSD.compareTo(b.priceUSD));
    return partnerTransfers;
  }

  /// Fetches verified landmark categories from the destination provider.
  Future<List<AttractionModel>> searchAttractions({
    required String city,
    String? category,
    String? country,
    String? language,
    double? latitude,
    double? longitude,
  }) async =>
      (await searchAttractionPage(
        city: city,
        category: category,
        country: country,
        language: language,
        latitude: latitude,
        longitude: longitude,
      ))
          .attractions;

  Future<AttractionSearchPage> searchAttractionPage({
    required String city,
    String? category,
    String? country,
    String? language,
    double? latitude,
    double? longitude,
    double? south,
    double? west,
    double? north,
    double? east,
    String? placeId,
    String? query,
    int limit = 40,
    int offset = 0,
  }) async {
    if (useMockMode) {
      throw StateError(
        'OpenTripMap landmark search requires the configured live backend.',
      );
    }
    _attractionSearchCancelToken?.cancel('A newer landmark search started');
    final cancelToken = CancelToken();
    _attractionSearchCancelToken = cancelToken;
    try {
      final res = await _dio.get(
        '/attractions/search',
        queryParameters: {
          'city': city,
          if (category != null && category != 'all') 'category': category,
          if (country != null && country.isNotEmpty) 'country': country,
          if (language != null && language.isNotEmpty) 'lang': language,
          if (latitude != null) 'lat': latitude,
          if (longitude != null) 'lon': longitude,
          if (south != null) 'bbox_south': south,
          if (west != null) 'bbox_west': west,
          if (north != null) 'bbox_north': north,
          if (east != null) 'bbox_east': east,
          if (placeId != null && placeId.isNotEmpty) 'place_id': placeId,
          if (query != null && query.isNotEmpty) 'query': query,
          'limit': limit,
          'offset': offset,
        },
        cancelToken: cancelToken,
      );
      final data = res.data;
      if (data is Map && data['city_found'] == false) {
        throw const AttractionCityNotFoundException();
      }
      if (data is! Map || data['attractions'] is! List) {
        throw const FormatException('Unexpected attractions response');
      }
      final page = AttractionSearchPage.fromJson(
        Map<String, dynamic>.from(data),
      );
      return AttractionSearchPage(
        attractions: page.attractions.where(_isLandmarkCategory).toList(),
        totalCount: page.totalCount,
        hasMore: page.hasMore,
        warnings: page.warnings,
      );
    } finally {
      if (identical(_attractionSearchCancelToken, cancelToken)) {
        _attractionSearchCancelToken = null;
      }
    }
  }

  /// Landmarks from all Libyan cities, in a new order on every call. This does
  /// not share the search cancel token, so it survives a landmark search.
  Future<List<AttractionModel>> featuredAttractions({int limit = 20}) async {
    if (useMockMode) return const [];
    final response = await _dio.get(
      '/attractions/featured',
      queryParameters: {'limit': limit},
    );
    final data = response.data;
    if (data is! Map || data['attractions'] is! List) {
      throw const FormatException('Unexpected featured landmarks response');
    }
    return AttractionSearchPage.fromJson(Map<String, dynamic>.from(data))
        .attractions
        .where(_isLandmarkCategory)
        .toList();
  }

  Future<AttractionMapViewport> searchAttractionMap({
    required double south,
    required double west,
    required double north,
    required double east,
    required double zoom,
    String? category,
    int minRate = 0,
    String? language,
  }) async {
    if (useMockMode) {
      throw StateError(
        'OpenTripMap landmark search requires the configured live backend.',
      );
    }
    _attractionMapCancelToken
        ?.cancel('A newer landmark viewport was requested');
    final cancelToken = CancelToken();
    _attractionMapCancelToken = cancelToken;
    try {
      final response = await _dio.get(
        '/attractions/map',
        queryParameters: {
          'south': south,
          'west': west,
          'north': north,
          'east': east,
          'zoom': zoom.round(),
          if (category != null && category.isNotEmpty) 'category': category,
          'min_rate': minRate,
          if (language != null && language.isNotEmpty) 'lang': language,
        },
        cancelToken: cancelToken,
      );
      if (response.data is! Map ||
          (response.data as Map)['attractions'] is! List) {
        throw const FormatException('Unexpected landmark map response');
      }
      return AttractionMapViewport.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } finally {
      if (identical(_attractionMapCancelToken, cancelToken)) {
        _attractionMapCancelToken = null;
      }
    }
  }

  bool _isLandmarkCategory(AttractionModel attraction) => const {
        'historical',
        'natural',
        'cultural',
        'architecture',
        'landmark',
        'market',
        'museum',
        'park',
        'beach',
      }.contains(attraction.category.toLowerCase());

  Future<List<AttractionPlaceSuggestion>> searchAttractionSuggestions(
    String query, {
    String? language,
    double? latitude,
    double? longitude,
  }) async {
    final normalizedQuery = query.trim();
    if (normalizedQuery.length < 2) return const [];
    final normalizedKey = _normalizeAttractionQuery(normalizedQuery);
    final cacheKey = '${language ?? 'en'}:$normalizedKey:'
        '${latitude?.toStringAsFixed(2) ?? ''}:'
        '${longitude?.toStringAsFixed(2) ?? ''}';
    final cached = _attractionSuggestionCache[cacheKey];
    if (cached != null && DateTime.now().isBefore(cached.expiresAt)) {
      return cached.suggestions;
    }
    _attractionSuggestionCancelToken
        ?.cancel('A newer landmark query was typed');
    final cancelToken = CancelToken();
    _attractionSuggestionCancelToken = cancelToken;
    try {
      final response = await _dio.get(
        '/attractions/suggestions',
        queryParameters: {
          'query': normalizedQuery,
          if (language != null && language.isNotEmpty) 'lang': language,
          if (latitude != null) 'lat': latitude,
          if (longitude != null) 'lon': longitude,
        },
        cancelToken: cancelToken,
      );
      final data = response.data;
      if (data is! Map || data['suggestions'] is! List) return const [];
      final suggestions = (data['suggestions'] as List)
          .whereType<Map>()
          .map((item) => AttractionPlaceSuggestion.fromJson(
                Map<String, dynamic>.from(item),
              ))
          .where((item) => item.label.isNotEmpty)
          .toList(growable: false);
      _attractionSuggestionCache[cacheKey] = _TimedSuggestionCache(
        DateTime.now().add(const Duration(minutes: 5)),
        suggestions,
      );
      if (_attractionSuggestionCache.length > 200) {
        _attractionSuggestionCache
            .remove(_attractionSuggestionCache.keys.first);
      }
      return suggestions;
    } finally {
      if (identical(_attractionSuggestionCancelToken, cancelToken)) {
        _attractionSuggestionCancelToken = null;
      }
    }
  }

  String _normalizeAttractionQuery(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064b-\u065f\u0670\u0640]'), '')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// Records one anonymous place visit per device and UTC day.
  Future<void> recordAttractionVisit(String attractionId) async {
    if (useMockMode) return;
    final visitorId = await _dailyAttractionVisitorId();
    await _dio.post(
      '/attractions/${Uri.encodeComponent(attractionId)}/visits',
      data: {'visitor_id': visitorId},
    );
  }

  Future<String> _dailyAttractionVisitorId() async {
    final preferences = await SharedPreferences.getInstance();
    final now = DateTime.now().toUtc();
    final date = '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
    const dateKey = 'attraction_visitor_token_date';
    const tokenKey = 'attraction_visitor_token';
    if (preferences.getString(dateKey) == date) {
      final existing = preferences.getString(tokenKey);
      if (existing != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(existing)) {
        return existing;
      }
    }

    final random = Random.secure();
    final token = List<int>.generate(16, (_) => random.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    await preferences.setString(dateKey, date);
    await preferences.setString(tokenKey, token);
    return token;
  }

  Future<List<AttractionModel>> nearbyAttractions({
    required double lat,
    required double lng,
    double radiusMeters = 5000,
    String? category,
  }) async {
    if (useMockMode) {
      if (category == 'restaurant' || category == 'cafe') {
        await Future.delayed(_mockDelay);
        final all = MockDataService.attractions();
        return all.where((a) => a.category == category).toList();
      }
      throw StateError(
        'OpenTripMap nearby landmarks require the configured live backend.',
      );
    }
    try {
      final res = await _dio.get(
        '/attractions/nearby',
        queryParameters: {
          'lat': lat,
          'lng': lng,
          'radius': radiusMeters,
          if (category != null) 'category': category,
        },
      );
      final attractions = (res.data['attractions'] as List)
          .map((a) => AttractionModel.fromJson(a as Map<String, dynamic>))
          .toList();
      return attractions;
    } catch (_) {
      if (category == 'restaurant' || category == 'cafe') {
        final all = MockDataService.attractions();
        return all.where((a) => a.category == category).toList();
      }
      rethrow;
    }
  }

  Future<List<AttractionModel>> nearbyRestaurants({
    required double lat,
    required double lng,
    double radiusMeters = 3000,
  }) =>
      nearbyAttractions(
        lat: lat,
        lng: lng,
        radiusMeters: radiusMeters,
        category: 'restaurant',
      );

  Future<List<AttractionModel>> nearbyCafes({
    required double lat,
    required double lng,
    double radiusMeters = 3000,
  }) =>
      nearbyAttractions(
        lat: lat,
        lng: lng,
        radiusMeters: radiusMeters,
        category: 'cafe',
      );

  String _formatDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ── Bookings (الرحلات في TripModel، والباقي في BookingModel) ────────────
  // في وضع المحاكاة بتتخزن محليًا (SharedPreferences) عشان تفضل موجودة حتى
  // بعد ما تقفل التطبيق. لما الباك اند يشتغل، هترجع تتخزن على السيرفر فعليًا
  // من غير أي تغيير في الشاشات اللي بتنادي الدوال دي.

  // مربوطين بإيميل الحساب الحالي — عشان رحلات/حجوزات حساب متتخلطش بحساب تاني
  // على نفس الجهاز.
  String get _flightTripsKey =>
      'local_flight_trips_${currentUser?.email ?? 'guest'}';
  String get _bookingsKey => 'local_bookings_${currentUser?.email ?? 'guest'}';

  Future<ApiResult<TripModel>> createFlightTrip(
    TripModel trip, {
    int? paymentAttemptId,
    List<Map<String, Object?>> passengers = const [],
  }) async {
    if (useMockMode) {
      final result = await _request(() async {
        await Future.delayed(_mockDelay);
        final all = await _loadLocalFlightTrips();
        all.insert(0, trip);
        await _saveLocalFlightTrips(all);
        return trip;
      });
      if (result.isSuccess) flightTripsRevision.value++;
      return result;
    }
    final result = await _request(() async {
      final res = await _dio.post('/trips', data: {
        ...trip.toJson(),
        if (passengers.isNotEmpty) 'passengers': passengers,
        if (paymentAttemptId != null) 'payment_attempt_id': paymentAttemptId,
      });
      return TripModel.fromJson(res.data['trip'] as Map<String, dynamic>);
    });
    if (result.isSuccess) flightTripsRevision.value++;
    return result;
  }

  Future<ApiResult<bool>> checkFlightAvailability({
    required DateTime departureDate,
    required DateTime arrivalDate,
    DateTime? returnDate,
  }) async {
    return _request(() async {
      final res = await _dio.get(
        '/trips/availability',
        queryParameters: {
          'departure_date': departureDate.toUtc().toIso8601String(),
          'arrival_date': arrivalDate.toUtc().toIso8601String(),
          if (returnDate != null)
            'return_date': returnDate.toUtc().toIso8601String(),
        },
      );
      return res.data['available'] == true;
    });
  }

  Future<ApiResult<List<TripModel>>> getMyFlightTrips() async {
    if (await _getToken() == null) {
      return ApiResult.success(const []);
    }
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        return _loadLocalFlightTrips();
      });
    }
    return _request(() async {
      final res = await _dio.get('/trips');
      final trips = (res.data['trips'] as List)
          .map((t) => TripModel.fromJson(t as Map<String, dynamic>))
          .toList();
      return trips;
    });
  }

  /// إلغاء رحلة. الرحلة بتتحذف نهائيًا من قائمة الحجوزات — مش بس بتتحول
  /// لحالة "ملغاة" — عشان "الرحلة القادمة" ما تفضلش شايفة حجز اتلغى.
  Future<ApiResult<Map<String, dynamic>>> cancelFlightTrip(
      TripModel trip) async {
    if (useMockMode) {
      final result = await _request(() async {
        await Future.delayed(_mockDelay);
        final all = await _loadLocalFlightTrips();
        final index = all.indexWhere((t) => t.id == trip.id);
        if (index >= 0) {
          all[index] = all[index].copyWith(
            status: 'cancelled',
            refundStatus: 'pending_airline_review',
            refundMethod: 'original_payment_method',
          );
        }
        await _saveLocalFlightTrips(all);
        return <String, dynamic>{
          'status': 'cancelled',
          'refund_status': 'pending_airline_review',
          'refund_method': 'original_payment_method',
        };
      });
      if (result.isSuccess) flightTripsRevision.value++;
      return result;
    }
    final result = await _request(() async {
      final response = await _dio.delete('/trips/${trip.id}');
      return Map<String, dynamic>.from(response.data as Map);
    });
    if (result.isSuccess) flightTripsRevision.value++;
    return result;
  }

  Future<ApiResult<BookingModel>> createBooking(
    BookingModel booking, {
    int? paymentAttemptId,
  }) async {
    if (useMockMode) {
      final result = await _request(() async {
        await Future.delayed(_mockDelay);
        final all = await _loadLocalBookings();
        all.insert(0, booking);
        await _saveLocalBookings(all);
        return booking;
      });
      if (result.isSuccess) bookingsRevision.value++;
      return result;
    }
    final result = await _request(() async {
      final res = await _dio.post('/bookings', data: {
        ...booking.toJson(),
        if (paymentAttemptId != null) 'payment_attempt_id': paymentAttemptId,
      });
      return BookingModel.fromJson(res.data['booking'] as Map<String, dynamic>);
    });
    if (result.isSuccess) {
      bookingsRevision.value++;
      KeptPayments.instance.used(paymentAttemptId);
    }
    return result;
  }

  Future<ApiResult<void>> cancelBooking(BookingModel booking) async {
    if (useMockMode) {
      final result = await _request(() async {
        await Future.delayed(_mockDelay);
        final all = await _loadLocalBookings();
        final index = all.indexWhere((item) => item.id == booking.id);
        if (index < 0) {
          throw StateError('The booking could not be found.');
        }
        final existing = all[index];
        all[index] = BookingModel(
          id: existing.id,
          type: existing.type,
          title: existing.title,
          subtitle: existing.subtitle,
          date: existing.date,
          endDate: existing.endDate,
          price: existing.price,
          refCode: existing.refCode,
          status: 'cancelled',
          imageUrl: existing.imageUrl,
          partnerListingId: existing.partnerListingId,
          rooms: existing.rooms,
          bookingCurrencyCode: existing.bookingCurrencyCode,
          bookingDisplayAmount: existing.bookingDisplayAmount,
        );
        await _saveLocalBookings(all);
      });
      if (result.isSuccess) bookingsRevision.value++;
      return result;
    }

    final result = await _request(() async {
      await _dio.delete('/bookings/${Uri.encodeComponent(booking.id)}');
    });
    if (result.isSuccess) bookingsRevision.value++;
    return result;
  }

  Future<ApiResult<bool>> checkBookingAvailability({
    required BookingType type,
    required String title,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    return _request(() async {
      final response = await _dio.get(
        '/bookings/availability',
        queryParameters: {
          'type': type.name,
          'title': title,
          'start_date': startDate.toUtc().toIso8601String(),
          'end_date': endDate.toUtc().toIso8601String(),
        },
      );
      return response.data['available'] == true;
    });
  }

  Future<ApiResult<List<BookingModel>>> getMyBookings() async {
    if (await _getToken() == null) {
      return ApiResult.success(const []);
    }
    if (useMockMode) {
      return _request(() async {
        await Future.delayed(_mockDelay);
        return _loadLocalBookings();
      });
    }
    return _request(() async {
      final res = await _dio.get('/bookings');
      final bookings = (res.data['bookings'] as List)
          .map((b) => BookingModel.fromJson(b as Map<String, dynamic>))
          .toList();
      return bookings;
    });
  }

  Future<List<TripModel>> _loadLocalFlightTrips() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_flightTripsKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .map((e) => TripModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _saveLocalFlightTrips(List<TripModel> trips) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _flightTripsKey,
      jsonEncode(trips.map((t) => t.toJson()).toList()),
    );
  }

  Future<List<BookingModel>> _loadLocalBookings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_bookingsKey);
    if (raw == null || raw.isEmpty) return [];
    final list = jsonDecode(raw) as List;
    return list
        .map((e) => BookingModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> _saveLocalBookings(List<BookingModel> bookings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _bookingsKey,
      jsonEncode(bookings.map((b) => b.toJson()).toList()),
    );
  }

  // ── Mock helpers ────────────────────────────────────────────────────────

  UserModel _mockUser(String email) {
    final namePart = email.contains('@') ? email.split('@').first : email;
    final displayName = namePart.isEmpty
        ? 'Scoutly User'
        : namePart[0].toUpperCase() + namePart.substring(1);
    return UserModel(
      id: email.hashCode,
      name: displayName,
      email: email,
      phone: '+201000000000',
    );
  }

  // ── Token helpers ────────────────────────────────────────────────────────

  // التوكن محفوظ مشفّراً (Keychain / Keystore) وليس في SharedPreferences.
  final SecureTokenStore _tokens = SecureTokenStore();

  Future<void> _saveToken(String token) => _tokens.write(token);

  Future<void> _clearToken() => _tokens.clear();

  Future<String?> _getToken() => _tokens.read();

  // ── User persistence (لوضع Mock فقط) ──────────────────────────────────
  // بيانات المستخدم نفسه (مش التوكن) — عشان restoreSession يرجّع نفس
  // الحساب اللي كان مسجّل دخول فعليًا بدل ما يخترع يوزر ثابت (demo).
  static const _localUserKey = 'local_current_user';

  Future<void> _saveUserLocally(UserModel user) async {
    await SecureLocalStore.instance
        .write(_localUserKey, jsonEncode(user.toJson()));
  }

  Future<UserModel?> _loadLocalUser() async {
    final raw = await SecureLocalStore.instance.read(_localUserKey);
    if (raw == null) return null;
    return UserModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  /// Where this account's Scoutly AI chat history is kept on the device.
  static String chatHistoryKey(String? email) =>
      'zen_chat_history_${email ?? 'guest'}';

  /// Signing out removes the profile and this account's chat history, so
  /// the next person on the device sees neither.
  Future<void> _clearLocalUser() async {
    final email = currentUser?.email;
    await SecureLocalStore.instance.delete(_localUserKey);
    if (email != null) {
      await SecureLocalStore.instance.delete(chatHistoryKey(email));
    }
  }

  // ── Generic wrapper ──────────────────────────────────────────────────────

  Future<ApiResult<T>> _request<T>(Future<T> Function() fn) async {
    try {
      final result = await fn();
      return ApiResult.success(result);
    } on DioException catch (e) {
      final responseData = e.response?.data;
      var responseMessage = _extractResponseMessage(responseData);
      if (responseData is ResponseBody && responseMessage == null) {
        final body = await responseData.stream
            .cast<List<int>>()
            .transform(utf8.decoder)
            .join();
        try {
          responseMessage = _extractResponseMessage(jsonDecode(body));
        } on FormatException {
          responseMessage = null;
        }
      }
      _forgetUnusablePayment(e, responseMessage);
      final msg = await _localizedRequestError(e, responseMessage);
      return ApiResult.failure(msg);
    } catch (e, stack) {
      if (e is! UserFacingException) {
        debugPrint('Unexpected API client error: $e\n$stack');
      }
      return ApiResult.failure(await _localizedRequestError(e));
    }
  }

  /// A payment the server refuses for good must not be offered again.
  void _forgetUnusablePayment(DioException error, String? message) {
    final body = error.requestOptions.data;
    if (body is! Map || message == null) return;
    if (message == 'Payment attempt is already linked' ||
        message.startsWith('PAYMENT_ATTEMPT_')) {
      KeptPayments.instance.used(body['payment_attempt_id'] as int?);
    }
  }

  /// Texts in the language the user picked, for messages built outside a
  /// widget tree.
  AppLocalizations get _l10n =>
      lookupAppLocalizations(LocaleController.instance.locale);

  Future<String> _localizedRequestError(
    Object error, [
    String? serverMessage,
  ]) async {
    final l10n = _l10n;
    if (error is UserFacingException) return error.message;
    if (error is! DioException) return l10n.errorRequestFailed;

    final message = serverMessage?.trim();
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
      if (path.endsWith('/auth/register') || path.endsWith('/auth/login')) {
        return _arabicAuthValidationError(serverMessage);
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

  String _arabicAuthValidationError(String? serverMessage) {
    final message = serverMessage?.trim();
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

  String? _extractResponseMessage(Object? data) {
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
}

/// What came of trying to renew the session.
enum _Renewal { renewed, rejected, unreachable }

// Typedef لـ onSessionExpired callback (اسم مختلف عن VoidCallback بتاع Flutter
// عشان مايحصلش تعارض في الملفات اللي بتعمل import للاتنين مع بعض).
typedef SessionExpiredCallback = void Function();

/// An error whose message is already written for the user, in their language.
class UserFacingException implements Exception {
  final String message;
  const UserFacingException(this.message);

  @override
  String toString() => message;
}

/// Text to show the user for an unexpected [error]: its own message when it
/// was written for the user, otherwise a general one in their language.
String userErrorText(Object error) => error is UserFacingException
    ? error.message
    : lookupAppLocalizations(LocaleController.instance.locale).genericError;

/// The user's-language text for an error code the server sends as its
/// message, or null for any other message.
String? serverErrorText(String message, AppLocalizations l10n) =>
    switch (message.trim()) {
      'Unauthenticated' => l10n.errorSessionExpired,
      'BOOKING_SCHEDULE_CONFLICT' => l10n.bookingScheduleConflict,
      'FLIGHT_SCHEDULE_CONFLICT' => l10n.flightScheduleConflict,
      'The code is invalid or expired.' => l10n.errorResetCodeInvalid,
      'ANNOUNCEMENTS_NOT_INSTALLED' => l10n.announcementNotInstalled,
      'ANNOUNCEMENT_IMAGE_TOO_LARGE' => l10n.announcementImageTooLarge,
      'ANNOUNCEMENT_IMAGE_TYPE' => l10n.errorPhotoType,
      'ANNOUNCEMENT_OFFER_REQUIRED' => l10n.announcementOfferRequired,
      'ADMIN_REQUESTS_NOT_INSTALLED' => l10n.requestsNotInstalled,
      'PASSPORT_REQUEST_PENDING' => l10n.passportAlreadyPending,
      'PASSPORT_PHOTO_TYPE' => l10n.errorPhotoType,
      'TRIP_REQUEST_PENDING' => l10n.tripRequestAlreadyPending,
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

class AttractionCityNotFoundException implements Exception {
  const AttractionCityNotFoundException();
}

class _TimedSuggestionCache {
  final DateTime expiresAt;
  final List<AttractionPlaceSuggestion> suggestions;

  const _TimedSuggestionCache(this.expiresAt, this.suggestions);
}

/// Lowercases and trims a place name for comparison.
String _normPlace(String? value) => (value ?? '').trim().toLowerCase();

/// True when a listing's place and the typed place name the same city.
/// Mirrors the backend's LOWER(city) LIKE match, so a city-level listing still
/// surfaces when the typed origin or destination is longer or shorter.
bool _samePlace(String? listingPlace, String? typedPlace) {
  final listing = _normPlace(listingPlace);
  final typed = _normPlace(typedPlace);
  if (listing.isEmpty || typed.isEmpty) return false;
  return listing.contains(typed) || typed.contains(listing);
}

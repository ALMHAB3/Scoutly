package com.scoutly.api;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.text.Normalizer;
import java.sql.PreparedStatement;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.HexFormat;
import java.util.concurrent.TimeUnit;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.PreparedStatementCreator;
import org.springframework.jdbc.support.GeneratedKeyHolder;
import org.springframework.jdbc.support.KeyHolder;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.client.RestClient;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;
import org.springframework.web.util.UriComponentsBuilder;

import jakarta.servlet.http.HttpServletRequest;

@RestController
@RequestMapping("/api")
public class ApiController {
    private static final Logger LOG = LoggerFactory.getLogger(ApiController.class);
    private final JdbcTemplate jdbc;
    private final ProfilePhotoStorage profilePhotoStorage;
    private final EmailCodeService emailCodes;
    private final LandmarkProvider openTripMapAttractionService;
    private LandmarkCatalogService landmarkCatalogService;
    private FeaturedLandmarkService featuredLandmarkService;
    private LandmarkDataset landmarkDataset = LandmarkDataset.empty();
    private GeoapifyAirportService geoapifyAirportService;
    private final PasswordEncoder passwords = new BCryptPasswordEncoder();
    private final RestClient http = RestClient.create();
    private final String serpApiKey;
    private static final ObjectMapper JSON = new ObjectMapper();
    private final VisitBurstRateLimiter visitBurstRateLimiter = new VisitBurstRateLimiter();
    private final VisitClientLimiter visitClientLimiter = new VisitClientLimiter();
    private final ResetGuessLimiter resetGuessLimiter = new ResetGuessLimiter();
    /** Wrong passwords per account, and per client address, in 15 minutes. */
    static final int LOGIN_FAILURES_PER_ACCOUNT = 10;
    static final int LOGIN_FAILURES_PER_ADDRESS = 50;
    private final ResetGuessLimiter loginAccountLimiter =
            new ResetGuessLimiter(LOGIN_FAILURES_PER_ACCOUNT);
    private final ResetGuessLimiter loginAddressLimiter =
            new ResetGuessLimiter(LOGIN_FAILURES_PER_ADDRESS);
    static final int MAX_HELD_SEATS = 9;
    /** Paid Google Maps (SerpAPI) searches per account per hour. */
    static final int NEARBY_SEARCHES_PER_HOUR = 30;
    private final HourlyLimiter nearbySearchLimiter = new HourlyLimiter(NEARBY_SEARCHES_PER_HOUR);
    static final int SEAT_HOLDS_PER_HOUR = 6;
    static final int REGISTRATIONS_PER_HOUR = 5;
    /** Sign-up codes one client address may have mailed, to any email. */
    static final int SIGN_UP_CODES_PER_HOUR = 20;
    private final HourlyLimiter seatHoldLimiter = new HourlyLimiter(SEAT_HOLDS_PER_HOUR);
    private final HourlyLimiter registrationLimiter = new HourlyLimiter(REGISTRATIONS_PER_HOUR);
    private final HourlyLimiter signUpCodeLimiter = new HourlyLimiter(SIGN_UP_CODES_PER_HOUR);

    /** Database-backed limits; absent in unit tests, then memory alone applies. */
    private SharedRateLimiter sharedLimits;

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    void setSharedRateLimiter(SharedRateLimiter sharedLimits) {
        this.sharedLimits = sharedLimits;
    }

    private PassportDataEncryptionService passportEncryption;

    @org.springframework.beans.factory.annotation.Autowired
    void setPassportDataEncryption(PassportDataEncryptionService passportEncryption) {
        this.passportEncryption = passportEncryption;
    }

    private boolean sharedAcquire(String scope, String key, Duration window, int max) {
        return sharedLimits == null || sharedLimits.tryAcquire(scope, key, window, max);
    }

    private boolean sharedAllowed(String scope, String key, Duration window, int max) {
        return sharedLimits == null || sharedLimits.allowed(scope, key, window, max);
    }

    private final SessionTokenService sessionTokens;

    public ApiController(JdbcTemplate jdbc,
                         @Value("${serpapi.key:}") String serpApiKey,
                         ProfilePhotoStorage profilePhotoStorage,
                         EmailCodeService emailCodes,
                           LandmarkProvider openTripMapAttractionService) {
        this.jdbc = jdbc;
        this.sessionTokens = new SessionTokenService(jdbc);
        this.serpApiKey = serpApiKey;
        this.profilePhotoStorage = profilePhotoStorage;
        this.emailCodes = emailCodes;
        this.openTripMapAttractionService = openTripMapAttractionService;
    }

    /** Known payment methods and the group the app lists them under. */
    static final Map<String, String> KNOWN_PAYMENT_METHODS = new java.util.LinkedHashMap<>();
    static {
        // Shown by default, in this order.
        KNOWN_PAYMENT_METHODS.put("sadad", "wallets");
        KNOWN_PAYMENT_METHODS.put("edfaali", "wallets");
        KNOWN_PAYMENT_METHODS.put("yusr_pay", "wallets");
        KNOWN_PAYMENT_METHODS.put("masrafi_pay", "wallets");
        // Shown when PAYMENT_METHODS names them.
        KNOWN_PAYMENT_METHODS.put("sahary_pay", "wallets");
        KNOWN_PAYMENT_METHODS.put("mobicash", "wallets");
        KNOWN_PAYMENT_METHODS.put("tadawul", "cards");
    }

    /** The payment tiles the app shows when PAYMENT_METHODS is empty. */
    static final List<String> DEFAULT_PAYMENT_METHODS =
            List.of("sadad", "edfaali", "yusr_pay", "masrafi_pay");

    /**
     * Payment tiles to show, from {@code PAYMENT_METHODS} (comma separated,
     * e.g. "sadad,edfaali"). Empty = {@link #DEFAULT_PAYMENT_METHODS}.
     */
    private List<String> paymentMethods = List.of();
    private String paymentMode = "auto";

    @Value("${scoutly.payments.methods:}")
    public void setPaymentMethods(String configured) {
        this.paymentMethods = parsePaymentMethods(configured);
    }

    @Value("${scoutly.payments.mode:auto}")
    public void setPaymentMode(String configured) {
        this.paymentMode = configured == null
                ? "auto"
                : configured.trim().toLowerCase(Locale.ROOT);
    }

    static List<String> parsePaymentMethods(String configured) {
        if (configured == null || configured.isBlank()) return List.of();
        return java.util.Arrays.stream(configured.split(","))
                .map(id -> id.trim().toLowerCase(Locale.ROOT))
                .filter(KNOWN_PAYMENT_METHODS::containsKey)
                .distinct()
                .toList();
    }

    @GetMapping("/payments/methods")
    public Map<String, Object> paymentMethods(HttpServletRequest request) {
        requireUserId(request);
        boolean live = livePayments();
        List<String> payable = live ? livePaymentMethods() : offeredPaymentMethods();
        List<Map<String, Object>> methods = offeredPaymentMethods().stream()
                .map(id -> {
                    Map<String, Object> method = new LinkedHashMap<>();
                    method.put("id", id);
                    method.put("group", KNOWN_PAYMENT_METHODS.get(id));
                    // A tile whose gateway is not connected yet is shown, not payable.
                    method.put("available", payable.contains(id));
                    // Real payments open MyPay's hosted page.
                    if (live && payable.contains(id)) method.put("flow", "redirect");
                    return method;
                })
                .toList();
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("live", live);
        if (live) body.put("currency", "LYD");
        body.put("methods", methods);
        return body;
    }

    List<String> offeredPaymentMethods() {
        return paymentMethods.isEmpty() ? DEFAULT_PAYMENT_METHODS : paymentMethods;
    }

    // ── Real payments (MyPay) ─────────────────────────────────────────────

    /** App payment method → MyPay gateway alias. */
    static final Map<String, String> MYPAY_GATEWAYS = Map.of(
            "sadad", "sadad",
            "edfaali", "edfali",
            "yusr_pay", "yasr-pay",
            "masrafi_pay", "masrafi-pay",
            "sahary_pay", "sahary-pay",
            "mobicash", "mobicash",
            "tadawul", "moamalat");
    /** A converted amount may differ from the USD price by rounding only. */
    private static final BigDecimal PAYMENT_TOLERANCE = new BigDecimal("0.01");
    /** The app offers 1 to 10 rooms per hotel booking. */
    private static final int MAX_HOTEL_ROOMS = 10;
    /** partner_listings.tax_and_fees_percentage's default, used when it is missing. */
    private static final BigDecimal DEFAULT_HOTEL_TAX_AND_FEES = BigDecimal.valueOf(12);

    private MyPayClient mypay;
    private AppSettingsService appSettings;
    private ExchangeRateService exchangeRates;
    private String publicApiUrl = "";

    @Autowired(required = false)
    public void setMyPayClient(MyPayClient mypay) {
        this.mypay = mypay;
    }

    @Autowired(required = false)
    public void setAppSettingsService(AppSettingsService appSettings) {
        this.appSettings = appSettings;
    }

    @Autowired(required = false)
    public void setExchangeRateService(ExchangeRateService exchangeRates) {
        this.exchangeRates = exchangeRates;
    }

    /** Public URL of this API (ending in /api), where MyPay returns the customer. */
    @Value("${scoutly.payments.public-api-url:}")
    public void setPublicApiUrl(String url) {
        String value = url == null ? "" : url.trim();
        while (value.endsWith("/")) value = value.substring(0, value.length() - 1);
        this.publicApiUrl = value;
    }

    /** Real money is enabled by configured MyPay keys unless simulation is forced. */
    boolean livePayments() {
        return !"simulator".equals(paymentMode) && mypay != null && mypay.configured();
    }

    /** MyPay can take payments: keys set and a public https URL to return to. */
    private boolean mypayLive() {
        return livePayments() && publicApiUrl.startsWith("https://");
    }

    /** "mypay" when MyPay can take this offered method, otherwise null. */
    String gatewayFor(String method) {
        return offeredPaymentMethods().contains(method) && mypayLive()
                && MYPAY_GATEWAYS.containsKey(method) ? "mypay" : null;
    }

    /**
     * Offered methods MyPay can really take. A tile stays visible but
     * unavailable while MyPay has no keys or no public URL to return to.
     */
    List<String> livePaymentMethods() {
        return offeredPaymentMethods().stream()
                .filter(id -> gatewayFor(id) != null)
                .toList();
    }

    @Autowired
    public void setFeaturedLandmarkService(FeaturedLandmarkService featuredLandmarks) {
        this.featuredLandmarkService = featuredLandmarks;
    }

    @Autowired
    public void setLandmarkDataset(LandmarkDataset dataset) {
        this.landmarkDataset = dataset;
    }

    @Autowired
    public void setLandmarkCatalogService(LandmarkCatalogService catalogService) {
        this.landmarkCatalogService = catalogService;
    }

    @Autowired
    public void setGeoapifyAirportService(GeoapifyAirportService geocoder) {
        this.geoapifyAirportService = geocoder;
    }

    /** Mails the code that {@link #register} needs, to an address without an account. */
    @PostMapping("/auth/register/code")
    public ResponseEntity<?> sendSignUpCode(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        String email = text(body.get("email")).trim();
        if (!email.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "email", "Enter a valid email address."));
        }
        // Otherwise anyone could have messages sent to many strangers.
        String client = text(request.getRemoteAddr());
        if (!signUpCodeLimiter.tryAcquire("sign-up-code:" + client)
                || !sharedAcquire("sign-up-code", client, Duration.ofHours(1),
                        SIGN_UP_CODES_PER_HOUR)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of(
                    "message", "Too many sign-ups; try again later"));
        }
        // The name is checked again when the account is opened; here it saves a
        // visitor from confirming the email first.
        String username = text(body.get("username")).trim().toLowerCase(Locale.ROOT);
        if (!username.isEmpty()) {
            requireUsableUsername(username);
            Integer holders = jdbc.queryForObject(
                    "SELECT COUNT(*) FROM users WHERE username = ?", Integer.class, username);
            if (holders != null && holders > 0) {
                throw new ResponseStatusException(HttpStatus.CONFLICT, "USERNAME_TAKEN");
            }
        }
        try {
            if (!emailCodes.requestSignUpCode(email)) {
                return ResponseEntity.unprocessableEntity().body(validationError(
                        "email", "The email has already been taken."));
            }
        } catch (ResponseStatusException exception) {
            return ResponseEntity.status(exception.getStatusCode()).body(Map.of(
                    "message", text(exception.getReason())));
        }
        return ResponseEntity.ok(Map.of("message", "The confirmation code has been sent."));
    }

    /** Opens an account for an email confirmed with the code of {@link #sendSignUpCode}. */
    @PostMapping("/auth/register")
    @Transactional
    public ResponseEntity<?> register(@RequestParam String name,
                                      @RequestParam String email,
                                      @RequestParam String phone,
                                      @RequestParam String password,
                                      @RequestParam("password_confirmation") String confirmation,
                                      @RequestParam(value = "code", required = false) String code,
                                      @RequestParam(value = "username", required = false) String username,
                                      @RequestParam(value = "photo", required = false) MultipartFile photo,
                                      HttpServletRequest request) {
        if (name.isBlank() || !email.contains("@") || password.length() < 8 || !password.equals(confirmation)) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Invalid registration details");
        }
        String normalizedUsername = text(username).trim().toLowerCase(Locale.ROOT);
        if (!normalizedUsername.isEmpty()) requireUsableUsername(normalizedUsername);
        // Emails are stored lower-cased and compared without case, so
        // "Supplier@x" cannot be registered next to "supplier@x" and later be
        // picked up by case-insensitive lookups (login, partner promotion).
        String normalizedEmail = email.trim().toLowerCase(Locale.ROOT);
        String signUpClient = text(request.getRemoteAddr());
        if (!resetGuessLimiter.allowed(signUpClient) || !sharedAllowed("reset-guess", signUpClient,
                ResetGuessLimiter.WINDOW, ResetGuessLimiter.MAX_FAILURES)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of(
                    "message", "Too many attempts. Please wait, then try again."));
        }
        // An answer, not an exception, so that the wrong guess is saved.
        if (!emailCodes.useSignUpCode(normalizedEmail, text(code).trim())) {
            recordResetGuessFailure(signUpClient);
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "code", "The code is invalid or expired."));
        }
        // Accounts are free, so one address may only open a few per hour;
        // otherwise per-account limits (such as seat holds) mean little.
        if (!registrationLimiter.tryAcquire("register:" + signUpClient)
                || !sharedAcquire("register", signUpClient, Duration.ofHours(1),
                        REGISTRATIONS_PER_HOUR)) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS, "Too many sign-ups; try again later");
        }
        setLocalRlsSetting("app.auth_email", normalizedEmail);
        if (jdbc.queryForObject("SELECT COUNT(*) FROM users WHERE LOWER(email) = ?",
                Integer.class, normalizedEmail) > 0) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "email", "The email has already been taken."));
        }
        // The user name is part of the insert: a visitor who is signing up may
        // add their own row but not change it afterwards.
        long id;
        if (normalizedUsername.isEmpty()) {
            id = insert("INSERT INTO users (name, email, phone, password, created_at, updated_at) VALUES (?, ?, ?, ?, NOW(), NOW())",
                    name, normalizedEmail, phone, passwords.encode(password));
        } else {
            try {
                id = insert("INSERT INTO users (name, email, phone, password, username, created_at, updated_at) VALUES (?, ?, ?, ?, ?, NOW(), NOW())",
                        name, normalizedEmail, phone, passwords.encode(password), normalizedUsername);
            } catch (org.springframework.dao.DuplicateKeyException exception) {
                if (!text(exception.getMessage()).contains("users_username_unique")) throw exception;
                throw new ResponseStatusException(HttpStatus.CONFLICT, "USERNAME_TAKEN");
            }
        }
        String photoUrl = profilePhotoStorage.store(photo);
        if (photoUrl != null) saveProfilePhotoUrl(id, photoUrl);
        return ResponseEntity.status(HttpStatus.CREATED).body(authPayload(id, request));
    }

    @PostMapping("/auth/login")
    public ResponseEntity<?> login(@RequestBody Map<String, Object> body, HttpServletRequest request) {
        String email = text(body.get("email")).trim();
        String password = text(body.get("password"));
        // Wrong passwords are limited per account and per address, so a
        // password cannot be guessed by trying many in a row.
        String account = email.toLowerCase(Locale.ROOT);
        String address = text(request.getRemoteAddr());
        if (!loginAccountLimiter.allowed(account) || !loginAddressLimiter.allowed(address)
                || !sharedAllowed("login-account", account, ResetGuessLimiter.WINDOW,
                        LOGIN_FAILURES_PER_ACCOUNT)
                || !sharedAllowed("login-address", address, ResetGuessLimiter.WINDOW,
                        LOGIN_FAILURES_PER_ADDRESS)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of(
                    "message", "Too many attempts. Please wait, then try again."));
        }
        setLocalRlsSetting("app.auth_email", email.toLowerCase(Locale.ROOT));
        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT id, password FROM users WHERE email = ?", email);
        if (rows.isEmpty()) {
            rows = jdbc.queryForList("""
                    SELECT id, password FROM users WHERE LOWER(email) = LOWER(?)
                    ORDER BY id LIMIT 2
                    """, email);
        }
        if (rows.size() != 1 ||
                !passwords.matches(password, text(rows.getFirst().get("password")))) {
            loginAccountLimiter.recordFailure(account);
            loginAddressLimiter.recordFailure(address);
            sharedAcquire("login-account", account, ResetGuessLimiter.WINDOW,
                    LOGIN_FAILURES_PER_ACCOUNT);
            sharedAcquire("login-address", address, ResetGuessLimiter.WINDOW,
                    LOGIN_FAILURES_PER_ADDRESS);
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "email", "The provided credentials are incorrect."));
        }
        return ResponseEntity.ok(authPayload(number(rows.getFirst().get("id")), request));
    }

    @PostMapping("/auth/forgot-password")
    public ResponseEntity<?> forgotPassword(@RequestBody Map<String, Object> body) {
        String email = text(body.get("email")).trim();
        if (!email.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "email", "Enter a valid email address."));
        }
        try {
            emailCodes.requestCode(email);
        } catch (ResponseStatusException exception) {
            return ResponseEntity.status(exception.getStatusCode()).body(Map.of(
                    "message", text(exception.getReason())));
        }
        return ResponseEntity.ok(Map.of(
                "message", "If an account exists for that email, a reset code has been sent."));
    }

    @PostMapping("/auth/verify-code")
    public ResponseEntity<?> verifyResetCode(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        String email = text(body.get("email")).trim();
        String code = text(body.get("code")).trim();
        if (!email.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "email", "Enter a valid email address."));
        }
        String client = text(request.getRemoteAddr());
        if (!resetGuessLimiter.allowed(client) || !sharedAllowed("reset-guess", client,
                ResetGuessLimiter.WINDOW, ResetGuessLimiter.MAX_FAILURES)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of(
                    "message", "Too many attempts. Please wait, then try again."));
        }
        if (!emailCodes.verifyCode(email, code)) {
            recordResetGuessFailure(client);
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "code", "The code is invalid or expired."));
        }
        return ResponseEntity.ok(Map.of("message", "The reset code is valid."));
    }

    @PostMapping("/auth/reset-password")
    public ResponseEntity<?> resetPassword(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        String email = text(body.get("email")).trim();
        String code = text(body.get("code")).trim();
        String password = text(body.get("password"));
        String confirmation = text(body.get("password_confirmation"));
        if (!email.matches("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$")) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "email", "Enter a valid email address."));
        }
        if (password.length() < 8) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "password", "The password must be at least 8 characters."));
        }
        if (!password.equals(confirmation)) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "password", "The password confirmation does not match."));
        }
        String client = text(request.getRemoteAddr());
        if (!resetGuessLimiter.allowed(client) || !sharedAllowed("reset-guess", client,
                ResetGuessLimiter.WINDOW, ResetGuessLimiter.MAX_FAILURES)) {
            return ResponseEntity.status(HttpStatus.TOO_MANY_REQUESTS).body(Map.of(
                    "message", "Too many attempts. Please wait, then try again."));
        }
        if (!emailCodes.resetPassword(email, code, password)) {
            recordResetGuessFailure(client);
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "code", "The code is invalid or expired."));
        }
        return ResponseEntity.ok(Map.of("message", "Password reset successfully."));
    }

    @GetMapping("/auth/me")
    public Map<String, Object> me(HttpServletRequest request) {
        long userId = requireUserId(request);
        return Map.of("user", userPayload(userId, request));
    }

    @PostMapping("/users/fcm-token")
    public ResponseEntity<?> registerFcmToken(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        requireUserId(request);
        String token = text(body.get("token")).trim();
        String platform = text(body.get("platform")).trim().toLowerCase(Locale.ROOT);
        if (token.isBlank() || token.length() > 4096
                || !Set.of("android", "ios", "web").contains(platform)) {
            return ResponseEntity.badRequest().body(validationError(
                    "token", "A valid FCM token and platform are required."));
        }
        Boolean registered = jdbc.queryForObject(
                "SELECT public.zentrip_register_user_push_token(?, ?)",
                Boolean.class, token, platform);
        if (!Boolean.TRUE.equals(registered)) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "token", "The FCM token could not be registered."));
        }
        return ResponseEntity.ok(Map.of("message", "Notification token registered."));
    }

    @DeleteMapping("/users/fcm-token")
    public ResponseEntity<Void> removeFcmToken(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String token = text(body.get("token")).trim();
        if (token.isBlank() || token.length() > 4096) {
            return ResponseEntity.badRequest().build();
        }
        jdbc.update(
                "DELETE FROM public.user_push_tokens WHERE user_id = ? AND token = ?",
                userId, token);
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/notifications")
    public Map<String, Object> userNotifications(
            @RequestParam(defaultValue = "50") int limit,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        if (!userNotificationsTableAvailable()) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE,
                    "Notification storage migration is required");
        }
        int boundedLimit = Math.max(1, Math.min(limit, 100));
        List<Map<String, Object>> notifications = jdbc.queryForList("""
                SELECT id, kind, title_en, title_ar, body_en, body_ar,
                       target_type, target_id, booking_ref, created_at,
                       (read_at IS NOT NULL) AS is_read
                FROM public.user_notifications
                WHERE user_id = ?
                ORDER BY created_at DESC, id DESC
                LIMIT ?
                """, userId, boundedLimit);
        return Map.of("notifications", notifications);
    }

    @PutMapping("/notifications/{notificationId}/read")
    public ResponseEntity<?> markNotificationRead(
            @PathVariable long notificationId,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        if (!userNotificationsTableAvailable()) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE,
                    "Notification storage migration is required");
        }
        int updated = jdbc.update("""
                UPDATE public.user_notifications
                SET read_at = COALESCE(read_at, NOW())
                WHERE id = ? AND user_id = ?
                """, notificationId, userId);
        if (updated == 0) {
            return ResponseEntity.notFound().build();
        }
        return ResponseEntity.noContent().build();
    }

    @PutMapping("/notifications/read-all")
    public Map<String, Object> markAllNotificationsRead(
            HttpServletRequest request) {
        long userId = requireUserId(request);
        if (!userNotificationsTableAvailable()) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE,
                    "Notification storage migration is required");
        }
        int updated = jdbc.update("""
                UPDATE public.user_notifications
                SET read_at = NOW()
                WHERE user_id = ? AND read_at IS NULL
                """, userId);
        return Map.of("updated", updated);
    }

    /** Mirrors the users_username_format database check. */
    private static final java.util.regex.Pattern USERNAME =
            java.util.regex.Pattern.compile("[a-z][a-z0-9_]{3,19}");

    /** Transactional, so that a refused user name leaves nothing half-saved. */
    @PostMapping("/profile")
    @Transactional
    public ResponseEntity<?> updateProfile(
            @RequestParam(value = "name", required = false) String name,
            @RequestParam(value = "phone", required = false) String phone,
            @RequestParam(value = "username", required = false) String username,
            @RequestParam(value = "photo", required = false) MultipartFile photo,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String normalizedName = text(name).trim();
        String normalizedPhone = text(phone).trim();
        if (normalizedName.isBlank() || normalizedName.length() > 255) {
            return ResponseEntity.unprocessableEntity().body(validationError("name", "The name field is required and must not exceed 255 characters."));
        }
        if (normalizedPhone.isBlank() || normalizedPhone.length() > 20) {
            return ResponseEntity.unprocessableEntity().body(validationError("phone", "The phone field is required and must not exceed 20 characters."));
        }

        // Older app versions do not send a user name; the saved one is kept.
        String normalizedUsername = text(username).trim().toLowerCase(Locale.ROOT);
        if (!normalizedUsername.isEmpty()) saveUsername(userId, normalizedUsername);

        String photoUrl = profilePhotoStorage.store(photo);
        jdbc.update("UPDATE users SET name = ?, phone = ?, updated_at = NOW() WHERE id = ?",
                normalizedName, normalizedPhone, userId);
        if (photoUrl != null) {
            jdbc.queryForList("SELECT photo_url FROM user_profiles WHERE user_id = ?",
                    String.class, userId).forEach(profilePhotoStorage::deleteReplaced);
            saveProfilePhotoUrl(userId, photoUrl);
        }
        return ResponseEntity.ok(Map.of("user", userPayload(userId, request)));
    }

    /** Refuses a malformed name, and any name before its column exists. */
    private void requireUsableUsername(String username) {
        if (!USERNAME.matcher(username).matches()) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "USERNAME_INVALID");
        }
        if (!Boolean.TRUE.equals(jdbc.queryForObject("""
                SELECT EXISTS (
                    SELECT 1 FROM pg_attribute
                    WHERE attrelid = to_regclass('public.users')
                      AND attname = 'username' AND NOT attisdropped)
                """, Boolean.class))) {
            // Migration 20261224_usernames has not been applied yet.
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "USERNAME_UNAVAILABLE");
        }
    }

    private void saveUsername(long userId, String username) {
        requireUsableUsername(username);
        try {
            jdbc.update("UPDATE users SET username = ?, updated_at = NOW() WHERE id = ?",
                    username, userId);
        } catch (org.springframework.dao.DuplicateKeyException exception) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "USERNAME_TAKEN");
        }
    }

    @PutMapping("/profile/password")
    public ResponseEntity<?> changePassword(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String currentPassword = text(body.get("current_password"));
        String newPassword = text(body.get("password"));
        String confirmation = text(body.get("password_confirmation"));
        List<Map<String, Object>> rows = jdbc.queryForList("SELECT password FROM users WHERE id = ?", userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
        if (!passwords.matches(currentPassword, text(rows.getFirst().get("password")))) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "current_password", "The current password is incorrect."));
        }
        if (newPassword.length() < 8) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "password", "The password must be at least 8 characters."));
        }
        if (!newPassword.equals(confirmation)) {
            return ResponseEntity.unprocessableEntity().body(validationError(
                    "password", "The password confirmation does not match."));
        }

        jdbc.update("UPDATE users SET password = ?, updated_at = NOW() WHERE id = ?",
                passwords.encode(newPassword), userId);
        String currentTokenHash = (String) request.getAttribute("authTokenHash");
        if (currentTokenHash != null) {
            sessionTokens.revokeOtherSessions(userId, currentTokenHash);
        }
        return ResponseEntity.ok(Map.of("message", "Password updated successfully"));
    }

    @PostMapping("/auth/logout")
    public Map<String, String> logout(HttpServletRequest request) {
        String tokenHash = (String) request.getAttribute("authTokenHash");
        requireUserId(request);
        sessionTokens.revokeSession(tokenHash);
        return Map.of("message", "Logged out successfully");
    }

    /**
     * Trades a refresh token for a new access and refresh token. Tokens are
     * 256 random bits, so guessing needs no attempt limit.
     */
    @PostMapping("/auth/refresh")
    public ResponseEntity<Map<String, Object>> refreshSession(@RequestBody Map<String, Object> body) {
        SessionTokenService.Refreshed result =
                sessionTokens.refresh(text(body.get("refresh_token")));
        if (result.issued() == null) {
            return ResponseEntity.status(HttpStatus.UNAUTHORIZED).body(Map.of(
                    "code", result.failure(),
                    "message", "Please sign in again."));
        }
        return ResponseEntity.ok()
                .header("Cache-Control", "no-store")
                .body(result.issued().toMap());
    }

    @PostMapping("/reviews")
    @Transactional
    public Map<String, Object> submitReview(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String itemId = text(body.get("item_id")).trim();
        String itemType = text(body.get("item_type")).trim().toLowerCase(Locale.ROOT);
        String comment = text(body.get("comment")).trim();
        BigDecimal rating;
        try {
            rating = new BigDecimal(text(body.get("rating")));
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Rating must be between 1 and 5");
        }
        if (itemId.isBlank() || itemId.length() > 100
                || !List.of("hotel", "car", "attraction", "package")
                        .contains(itemType)
                || rating.compareTo(BigDecimal.ONE) < 0
                || rating.compareTo(BigDecimal.valueOf(5)) > 0
                || rating.scale() > 1
                || comment.length() > 2000) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid review details");
        }
        requireReviewableItem(userId, itemId);
        jdbc.update("""
                INSERT INTO user_reviews (user_id, item_id, item_type, rating, comment)
                VALUES (?, ?, ?, ?, ?)
                ON CONFLICT (user_id, item_type, item_id)
                DO UPDATE SET
                    rating = EXCLUDED.rating,
                    comment = EXCLUDED.comment,
                    updated_at = NOW()
                """, userId, itemId, itemType, rating, comment);
        Map<String, Object> review = jdbc.queryForMap("""
                SELECT r.id::text AS id, r.item_id, r.item_type,
                       u.name AS user_name, r.rating, r.comment, r.created_at
                FROM user_reviews r
                JOIN users u ON u.id = r.user_id
                WHERE r.user_id = ? AND r.item_id = ? AND r.item_type = ?
                """, userId, itemId, itemType);
        return Map.of("review", review);
    }

    /**
     * Reviews of a Scoutly partner listing feed its public rating, so they
     * need a stay: a booking of that listing that is not cancelled and has
     * started. A review of one of the customer's own bookings needs that
     * booking to be theirs. Any other item id is refused.
     */
    private void requireReviewableItem(long userId, String itemId) {
        java.util.regex.Matcher partner =
                java.util.regex.Pattern.compile("^partner-(\\d{1,18})$").matcher(itemId);
        Integer matches;
        if (partner.matches()) {
            matches = jdbc.queryForObject("""
                    SELECT COUNT(*) FROM bookings
                    WHERE user_id = ? AND partner_listing_id = ?
                      AND LOWER(status) NOT IN ('cancelled', 'canceled')
                      AND "date" <= NOW()
                    """, Integer.class, userId, Long.parseLong(partner.group(1)));
        } else if (itemId.matches("^\\d{1,18}$")) {
            matches = jdbc.queryForObject(
                    "SELECT COUNT(*) FROM bookings WHERE id = ? AND user_id = ?",
                    Integer.class, Long.parseLong(itemId), userId);
        } else {
            // Places outside Scoutly's inventory (map attractions, external
            // hotels) cannot be tied to a stay, so they cannot be reviewed.
            matches = 0;
        }
        if (matches == null || matches == 0) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "REVIEW_REQUIRES_BOOKING");
        }
    }

    /**
     * Public. Row security hides other customers' accounts, so their reviews
     * come without a name instead of being left out.
     */
    @GetMapping("/reviews")
    public Map<String, Object> reviews(@RequestParam("item_id") String itemId) {
        List<Map<String, Object>> reviews = jdbc.queryForList("""
                SELECT r.id::text AS id, r.item_id, r.item_type,
                       COALESCE(u.name, '') AS user_name,
                       r.rating, r.comment, r.created_at
                FROM user_reviews r
                LEFT JOIN users u ON u.id = r.user_id
                WHERE r.item_id = ?
                ORDER BY r.created_at DESC, r.id DESC
                """, itemId);
        return Map.of("reviews", reviews);
    }

    @GetMapping("/offers")
    public Map<String, Object> offers() {
        boolean flightLinkSchemaReady = OfferSchema.hasFlightLinkColumn(jdbc);
        String linkedFlightColumn = flightLinkSchemaReady
                ? "o.flight_listing_id" : "NULL::BIGINT";
        String flightJoin = flightLinkSchemaReady
                ? "LEFT JOIN partner_listings fl ON fl.id = o.flight_listing_id"
                : "LEFT JOIN partner_listings fl ON FALSE";
        List<Map<String, Object>> payload = jdbc.queryForList("""
                SELECT o.id, o.title,
                       COALESCE(to_jsonb(o)->>'title_ar', '') AS title_ar,
                       o.location,
                       COALESCE(to_jsonb(o)->>'city_ar', '') AS city_ar,
                       o.country,
                       COALESCE(to_jsonb(o)->>'country_ar', '') AS country_ar,
                       o.destination_code, o.description,
                       COALESCE(to_jsonb(o)->>'description_ar', '') AS description_ar,
                       o.image_url, o.price_per_person,
                       (to_jsonb(o)->>'original_price_per_person')::numeric
                           AS original_price_per_person,
                       o.flight_price_per_person, o.hotel_price_per_night,
                       o.duration_nights, o.rating, o.review_count,
                       o.highlights,
                       COALESCE(to_jsonb(o)->'highlights_ar', '[]'::jsonb) AS highlights_ar,
                       o.is_featured, o.category,
                       %s AS flight_listing_id, COALESCE(m.badge, '') AS badge,
                       COALESCE(to_jsonb(m)->'itinerary', '[]'::jsonb) AS itinerary,
                       fl.id AS linked_flight_id, fl.title AS flight_title,
                       fl.city AS flight_city, fl.country AS flight_country,
                       fl.price AS linked_flight_price, fl.active AS flight_active,
                       fl.attributes AS flight_attributes, p.name AS flight_airline
                FROM offers o
                LEFT JOIN offer_catalog_metadata m ON m.offer_id = o.id
                %s
                LEFT JOIN partners p ON p.id = fl.partner_id
                WHERE o.is_active = TRUE
                ORDER BY o.is_featured DESC, o.sort_order ASC, o.title ASC
                """.formatted(linkedFlightColumn, flightJoin)).stream().map(row -> {
                    Map<String, Object> offer = new LinkedHashMap<>(row);
                    offer.put("highlights", parseHighlights(row.get("highlights")));
                    offer.put("highlights_ar", parseHighlights(row.get("highlights_ar")));
                    offer.put("itinerary", AdminController.parseItinerary(row.get("itinerary")));
                    Map<String, Object> flight = offerFlightPayload(row);
                    offer.put("flight", flight.isEmpty() ? null : flight);
                    String badge = row.get("badge") == null ? "" : row.get("badge").toString();
                    boolean featured = Boolean.TRUE.equals(row.get("is_featured"))
                            || "1".equals(String.valueOf(row.get("is_featured")))
                            || "true".equalsIgnoreCase(String.valueOf(row.get("is_featured")));
                    offer.put("badge", badge.isEmpty() && featured ? "Featured Offer" : badge);
                    Object linkedPrice = row.get("linked_flight_price");
                    Object flightPrice = linkedPrice == null
                            ? row.get("flight_price_per_person") : linkedPrice;
                    BigDecimal total = new BigDecimal(String.valueOf(
                            flightPrice == null ? 0 : flightPrice))
                            .add(new BigDecimal(String.valueOf(
                                    row.getOrDefault("hotel_price_per_night", 0)))
                                    .multiply(new BigDecimal(String.valueOf(
                                            row.getOrDefault("duration_nights", 0)))));
                    // One price for the whole offer, not split into flight and hotel.
                    if (total.signum() == 0 && row.get("price_per_person") != null) {
                        total = new BigDecimal(String.valueOf(row.get("price_per_person")));
                    }
                    offer.put("flight_price_per_person", flightPrice);
                    offer.put("price_per_person", total);
                    offer.put("total_price_per_person", total);
                    return offer;
                }).toList();
        return Map.of(
                "offers", payload,
                "flight_link_schema_ready", flightLinkSchemaReady);
    }

    private Map<String, Object> offerFlightPayload(Map<String, Object> row) {
        Object rawId = row.get("linked_flight_id");
        if (!(rawId instanceof Number number)) return Map.of();
        long id = number.longValue();
        Map<String, Object> attributes = flightAttributes(row.get("flight_attributes"));
        Map<String, Object> flight = new LinkedHashMap<>(attributes);
        flight.put("id", "partner-" + id);
        flight.put("partner_listing_id", id);
        flight.put("title", row.get("flight_title"));
        flight.put("city", row.get("flight_city"));
        flight.put("country", row.get("flight_country"));
        flight.put("airline", row.get("flight_airline"));
        flight.put("origin_city", value(attributes, "origin_city",
                text(row.get("flight_city"))));
        flight.put("destination_city", value(attributes, "destination_city", ""));
        flight.put("airline_code", value(attributes, "airline_code", ""));
        flight.put("flight_number", value(attributes, "flight_number", ""));
        flight.put("economy_price", row.get("linked_flight_price"));
        flight.put("airline_logo_url", value(attributes, "airline_logo_url", ""));
        flight.put("source", "partner");
        flight.put("is_active", Boolean.TRUE.equals(row.get("flight_active")));
        flight.put("status", Boolean.TRUE.equals(row.get("flight_active"))
                ? "published" : "inactive");
        return flight;
    }

    /**
     * Raised when stored landmark replies must be rebuilt; 2 added photos from
     * non-English Wikipedia articles and Libya-only city matching; 3 added the
     * bundled landmarks to suggestions.
     */
    private static final int LANDMARK_CACHE_REVISION = 3;

    @GetMapping("/attractions/search")
    public Map<String, Object> searchMonuments(
            @RequestParam(defaultValue = "") String city,
            @RequestParam(required = false) String category,
            @RequestParam(defaultValue = "") String country,
            @RequestParam(defaultValue = "en") String lang,
            @RequestParam(required = false) String query,
            @RequestParam(required = false) Double lat,
            @RequestParam(required = false) Double lon,
            @RequestParam(name = "bbox_south", required = false) Double bboxSouth,
            @RequestParam(name = "bbox_west", required = false) Double bboxWest,
            @RequestParam(name = "bbox_north", required = false) Double bboxNorth,
            @RequestParam(name = "bbox_east", required = false) Double bboxEast,
            @RequestParam(name = "place_id", required = false) String placeId,
            @RequestParam(defaultValue = "40") int limit,
            @RequestParam(defaultValue = "0") int offset,
            @RequestParam(defaultValue = "false") boolean diagnostics) {
        if (!isBlankString(country) && !LibyaScope.isLibya(country)) {
            return libyaOnly(emptyAttractionPage(), "attractions");
        }
        if (lat != null && lon != null && !LibyaScope.contains(lat, lon)) {
            return libyaOnly(emptyAttractionPage(), "attractions");
        }
        String categoryFilter = category == null ? "" : category.trim();
        String text = query == null ? "" : query.trim();
        boolean hasArea = lat != null && lon != null || !isBlankString(placeId)
                || bboxSouth != null && bboxWest != null
                        && bboxNorth != null && bboxEast != null;
        String wanted = text.isEmpty() ? city : text;
        LibyanPlaces.Place known = hasArea ? null : landmarkDataset.named(wanted);
        // A city keeps its name ("Ghadames"), whatever landmarks are called.
        LibyanPlaces.Place indexed = hasArea ? null : LibyanPlaces.resolve(wanted);
        if (known == null || indexed != null && !indexed.landmark()) known = indexed;
        boolean cityOnly = known != null && !known.landmark();
        List<Map<String, Object>> matches =
                text.isEmpty() || cityOnly || landmarkCatalogService == null
                        ? List.of()
                        : cachedLandmarksNamed(text, lang, categoryFilter);
        if (known == null && !hasArea) {
            if (!matches.isEmpty()) return landmarkPage(matches, limit, offset);
            known = LibyanPlaces.guess(wanted);
            if (known == null) known = landmarkDataset.guess(wanted);
        }
        if (known != null) {
            city = known.city();
            if (!Double.isNaN(known.latitude())) {
                lat = known.latitude();
                lon = known.longitude();
            }
        } else if (isBlankString(city) && !hasArea) {
            city = text;
        }
        if (isBlankString(country) && !isBlankString(city)) country = LibyaScope.COUNTRY_CODE;

        if (text.isEmpty() || known != null && !known.landmark()) {
            return withLocalNames(libyaOnly(discoveredAttractions(
                    city, country, lang, categoryFilter, lat, lon,
                    bboxSouth, bboxWest, bboxNorth, bboxEast, placeId,
                    limit, offset, diagnostics), "attractions"));
        }

        // A search for one landmark: it comes first, then what is around it.
        List<Map<String, Object>> places = new ArrayList<>(matches);
        Map<String, Object> area;
        try {
            area = discoveredAttractions(
                    city, country, lang, categoryFilter, lat, lon,
                    bboxSouth, bboxWest, bboxNorth, bboxEast, placeId,
                    100, 0, diagnostics);
        } catch (ResponseStatusException exception) {
            if (matches.isEmpty()) throw exception;
            return landmarkPage(matches, limit, offset);
        }
        Set<String> names = new HashSet<>(known == null ? List.of() : known.keys());
        names.add(LibyanPlaces.key(text));
        names.addAll(landmarkDataset.namesOf(text));
        Set<String> matched = new HashSet<>();
        matches.forEach(place -> matched.add(String.valueOf(place.get("id"))));
        Set<String> listed = new HashSet<>(matched);
        attractionList(area).stream()
                .filter(place -> listed.add(String.valueOf(place.get("id"))))
                .forEach(places::add);
        // The stored copy and the one just found may be the same landmark.
        List<Map<String, Object>> ordered = new ArrayList<>(
                landmarkDataset.complete(places, null, categoryFilter, false));
        ordered.sort(Comparator.comparing(place ->
                !matched.contains(String.valueOf(place.get("id")))
                        && !names.contains(LibyanPlaces.key(text(place.get("name"))))
                        && !names.contains(LibyanPlaces.key(
                                Objects.toString(place.get("name_ar"), "")))));
        Map<String, Object> combined = new LinkedHashMap<>(area);
        combined.put("attractions", ordered);
        combined.put("city_found",
                !ordered.isEmpty() || Boolean.TRUE.equals(area.get("city_found")));
        return withLocalNames(pagedArea(
                libyaOnly(combined, "attractions"), limit, offset, diagnostics));
    }

    private List<Map<String, Object>> cachedLandmarksNamed(
            String name, String language, String category) {
        return landmarkCatalogService.searchCachedPlaces(name, language, 100).stream()
                .filter(place -> isBlankString(category)
                        || category.equalsIgnoreCase(String.valueOf(place.get("category"))))
                .toList();
    }

    private Map<String, Object> landmarkPage(
            List<Map<String, Object>> places, int limit, int offset) {
        places = landmarkDataset.complete(places, null, "", false);
        Map<String, Object> response = emptyAttractionPage();
        response.put("attractions", places);
        response.put("candidate_count", places.size());
        response.put("city_found", true);
        return withLocalNames(pagedArea(
                libyaOnly(response, "attractions"), limit, offset, false));
    }

    @SuppressWarnings("unchecked")
    private static List<Map<String, Object>> attractionList(Map<String, Object> response) {
        return response != null && response.get("attractions") instanceof List<?> places
                ? (List<Map<String, Object>>) places : List.of();
    }

    private static Map<String, Object> withLocalNames(Map<String, Object> response) {
        Map<String, Object> named = new LinkedHashMap<>(response);
        named.put("attractions", attractionList(response).stream()
                .map(LibyanPlaces::withLocalNames).toList());
        return named;
    }

    /** A changing mix of landmarks from all Libyan cities for the home screen. */
    @GetMapping("/attractions/featured")
    public Map<String, Object> featuredAttractions(
            @RequestParam(defaultValue = "20") int limit) {
        List<Map<String, Object>> places = featuredLandmarkService == null
                ? List.of()
                : featuredLandmarkService.featured(
                        Math.min(60, Math.max(1, limit)), curatedAttractions("", ""));
        Map<String, Object> response = emptyAttractionPage();
        response.put("attractions", places);
        response.put("total_count", places.size());
        response.put("city_found", true);
        return response;
    }

    private static Map<String, Object> emptyAttractionPage() {
        Map<String, Object> response = new LinkedHashMap<>();
        response.put("attractions", List.of());
        response.put("source", "opentripmap");
        response.put("providers", List.of("opentripmap"));
        response.put("total_count", 0);
        response.put("has_more", false);
        response.put("warnings", List.of());
        response.put("city_found", false);
        return response;
    }

    /**
     * Scoutly covers Libya only: removes places outside the country from a
     * response list and adds an explanatory message when nothing is left.
     */
    static Map<String, Object> libyaOnly(Map<String, Object> response, String key) {
        Map<String, Object> filtered = new LinkedHashMap<>(response);
        if (response.get(key) instanceof List<?> items) {
            List<Object> kept = items.stream()
                    // Only places confirmed to be in Libya (by coordinates or
                    // country); places with no location at all are dropped.
                    .filter(item -> item instanceof Map<?, ?> place
                            && LibyaScope.containsPlace(place)
                            // Cached results can still hold battles and conflicts.
                            && ("results".equals(key) || !HistoricalEvents.isEvent(place)))
                    .map(item -> (Object) item)
                    .toList();
            int removed = items.size() - kept.size();
            filtered.put(key, kept);
            if (removed > 0 && response.get("total_count") instanceof Number total) {
                filtered.put("total_count", Math.max(kept.size(), total.intValue() - removed));
            }
            if (kept.isEmpty()) {
                filtered.putIfAbsent("message", LibyaScope.OUTSIDE_LIBYA_MESSAGE);
                if (filtered.containsKey("has_more")) filtered.put("has_more", false);
            }
        }
        return filtered;
    }

    @GetMapping("/places")
    public Map<String, Object> listCanonicalPlaces(
            @RequestParam(defaultValue = "") String query,
            @RequestParam(defaultValue = "") String city,
            @RequestParam(defaultValue = "") String country,
            @RequestParam(defaultValue = "") String category,
            @RequestParam(defaultValue = "en") String language,
            @RequestParam(defaultValue = "40") int limit,
            @RequestParam(defaultValue = "0") int offset) {
        if (landmarkCatalogService == null) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "The unified place catalog is unavailable.");
        }
        if (!isBlankString(country) && !LibyaScope.isLibya(country)) {
            return Map.of("places", List.of(), "total_count", 0,
                    "message", LibyaScope.OUTSIDE_LIBYA_MESSAGE);
        }
        return libyaOnly(landmarkCatalogService.listCanonicalPlaces(
                query, city, country, category, language, limit, offset), "places");
    }

    @PostMapping("/places/ingest")
    public Map<String, Object> ingestCanonicalPlaces(
            @RequestBody Map<String, Object> body) {
        if (landmarkCatalogService == null) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "The unified place catalog is unavailable.");
        }
        if (body == null || !(body.get("places") instanceof List<?> places)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "A places array is required.");
        }
        String source = body.get("source") == null
                ? "" : String.valueOf(body.get("source"));
        List<Map<String, Object>> ingested =
                landmarkCatalogService.ingestBatch(source, places);
        Map<String, Object> response = new LinkedHashMap<>();
        response.put("places", ingested);
        response.put("count", ingested.size());
        response.put("source", "opentripmap");
        return response;
    }

    public Map<String, Object> searchMonuments(
            String city, String category, String country, String lang) {
        return discoveredAttractions(
                city, country, lang, category == null ? "" : category.trim(),
                null, null, null, null, null, null, null, 40, 0, false);
    }

    @GetMapping("/attractions/suggestions")
    public Map<String, Object> suggestAttractionPlaces(
            @RequestParam(defaultValue = "") String query,
            @RequestParam(defaultValue = "en") String lang,
            @RequestParam(required = false) Double lat,
            @RequestParam(required = false) Double lon) {
        String cacheKey = null;
        Map<String, Object> cacheRequest = new LinkedHashMap<>();
        cacheRequest.put("area_kind", "suggestions");
        cacheRequest.put("rev", LANDMARK_CACHE_REVISION);
        cacheRequest.put("query", query == null ? "" : query.trim());
        cacheRequest.put("lang", lang);
        cacheRequest.put("lat", lat);
        cacheRequest.put("lon", lon);
        if (landmarkCatalogService != null) {
            cacheKey = landmarkCatalogService.cacheKey(cacheRequest);
            Map<String, Object> cached = landmarkCatalogService.cachedArea(cacheKey, false);
            if (cached != null && cached.get("suggestions") instanceof List<?>) {
                return libyaOnly(cached, "suggestions");
            }
        }

        List<Map<String, Object>> knownSuggestions =
                new ArrayList<>(LibyanPlaces.suggest(query, lang, 8));
        for (Map<String, Object> suggestion : landmarkDataset.suggest(query, lang, 8)) {
            Set<String> names = landmarkDataset.namesOf(String.valueOf(suggestion.get("label")));
            boolean listed = knownSuggestions.stream()
                    .filter(known -> "landmark".equals(known.get("result_type")))
                    .anyMatch(known -> names.contains(
                            LibyanPlaces.key(String.valueOf(known.get("label")))));
            if (!listed) knownSuggestions.add(suggestion);
        }
        List<Map<String, Object>> databaseSuggestions = landmarkCatalogService == null
                ? List.of()
                : landmarkCatalogService.searchAliases(query, lang, 12);
        List<Map<String, Object>> providerSuggestions;
        boolean providerAnswered = true;
        try {
            providerSuggestions = openTripMapAttractionService.suggestPlaces(
                    query, lang, lat, lon);
        } catch (ResponseStatusException exception) {
            if (exception.getStatusCode().value() != 503
                    || databaseSuggestions.isEmpty() && knownSuggestions.isEmpty()) {
                throw exception;
            }
            providerSuggestions = List.of();
            providerAnswered = false;
        }
        Map<String, Map<String, Object>> unique = new LinkedHashMap<>();
        for (Map<String, Object> known : knownSuggestions) {
            Map<String, Object> suggestion = new LinkedHashMap<>(known);
            if ("landmark".equals(known.get("result_type"))) {
                LibyanPlaces.Place landmark = LibyanPlaces.landmarkNamed(known.get("label"));
                databaseSuggestions.stream()
                        .filter(item -> landmark == LibyanPlaces.landmarkNamed(item.get("label")))
                        .findFirst()
                        .ifPresent(item -> suggestion.put("place_id", item.get("place_id")));
            }
            unique.putIfAbsent(suggestionIdentity(suggestion), suggestion);
        }
        List<Map<String, Object>> found = new ArrayList<>(databaseSuggestions);
        found.addAll(providerSuggestions);
        for (Map<String, Object> suggestion : found) {
            Set<String> names = landmarkDataset.namesOf(
                    String.valueOf(suggestion.get("label")));
            if ("landmark".equals(suggestion.get("result_type")) && knownSuggestions.stream()
                    .anyMatch(known -> "landmark".equals(known.get("result_type"))
                            && names.contains(LibyanPlaces.key(
                                    String.valueOf(known.get("label")))))) {
                continue;
            }
            // Already listed above under its local name.
            if ("city".equals(suggestion.get("result_type")) && knownSuggestions.stream()
                    .anyMatch(known -> "city".equals(known.get("result_type"))
                            && LibyanPlaces.sameSpot(known, suggestion))) {
                continue;
            }
            unique.putIfAbsent(suggestionIdentity(suggestion), suggestion);
        }
        Map<String, Object> response = new LinkedHashMap<>();
        response.put("suggestions", List.copyOf(unique.values()));
        response.put("source", "opentripmap");
        response.put("providers", List.of("opentripmap"));
        if (providerAnswered && !unique.isEmpty()
                && landmarkCatalogService != null && cacheKey != null) {
            landmarkCatalogService.cacheArea(cacheKey, cacheRequest, response);
        }
        return libyaOnly(response, "suggestions");
    }

    private static String suggestionIdentity(Map<String, Object> suggestion) {
        String id = text(suggestion.get("place_id"));
        if (id != null && !id.isBlank()) return id;
        return normalizeAttractionText(suggestion.get("label")) + "|"
                + suggestion.getOrDefault("latitude", "") + "|"
                + suggestion.getOrDefault("longitude", "");
    }

    public Map<String, Object> suggestAttractionPlaces(String query, String lang) {
        return suggestAttractionPlaces(query, lang, null, null);
    }

    @GetMapping("/attractions/map")
    public Map<String, Object> searchAttractionMap(
            @RequestParam double south,
            @RequestParam double west,
            @RequestParam double north,
            @RequestParam double east,
            @RequestParam(defaultValue = "8") int zoom,
            @RequestParam(defaultValue = "") String category,
            @RequestParam(name = "min_rate", defaultValue = "0") int minRate,
            @RequestParam(defaultValue = "en") String lang,
            @RequestParam(defaultValue = "100") int limit,
            @RequestParam(defaultValue = "0") int offset) {
        if (south < -90 || north > 90 || south >= north
                || west < -180 || west > 180 || east < -180 || east > 180
                || minRate < 0 || minRate > 3 || zoom < 0 || zoom > 24) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST, "Invalid map bounds or filter values.");
        }
        // Only the part of the viewport that overlaps Libya is searched.
        south = Math.max(south, LibyaScope.SOUTH);
        north = Math.min(north, LibyaScope.NORTH);
        west = Math.max(west, LibyaScope.WEST);
        east = Math.min(east, LibyaScope.EAST);
        if (south >= north || west >= east) {
            Map<String, Object> outside = emptyAttractionPage();
            outside.put("message", LibyaScope.OUTSIDE_LIBYA_MESSAGE);
            outside.put("map_zoom", zoom);
            outside.put("clusters", List.of());
            return outside;
        }
        Map<String, Object> response = libyaOnly(discoveredAttractions(
                "", "", lang, category, null, null,
                south, west, north, east, null,
                Math.min(100, Math.max(1, limit)), Math.max(0, offset), false,
                "viewport", zoom, minRate), "attractions");
        response.put("map_zoom", zoom);
        response.put("clusters", zoom < 7
                ? clusterAttractions(response.get("attractions"), zoom)
                : List.of());
        return response;
    }

    private static List<Map<String, Object>> clusterAttractions(Object rawPlaces, int zoom) {
        if (!(rawPlaces instanceof List<?> places) || places.isEmpty()) return List.of();
        double cellSize = 0.6 / Math.pow(2, Math.max(0, zoom - 2));
        Map<String, List<Map<String, Object>>> buckets = new LinkedHashMap<>();
        for (Object raw : places) {
            if (!(raw instanceof Map<?, ?> place)) continue;
            Double latitude = toDouble(place.get("latitude"));
            Double longitude = toDouble(place.get("longitude"));
            if (latitude == null || longitude == null) continue;
            String key = (int) Math.floor(latitude / cellSize) + ":"
                    + (int) Math.floor(longitude / cellSize);
            Map<String, Object> copy = new LinkedHashMap<>();
            place.forEach((placeKey, value) ->
                    copy.put(String.valueOf(placeKey), value));
            buckets.computeIfAbsent(key, ignored -> new ArrayList<>()).add(copy);
        }
        List<Map<String, Object>> clusters = new ArrayList<>();
        for (List<Map<String, Object>> bucket : buckets.values()) {
            if (bucket.size() < 2) continue;
            double latitude = bucket.stream()
                    .mapToDouble(place -> toDouble(place.get("latitude"))).average().orElse(0);
            double longitude = bucket.stream()
                    .mapToDouble(place -> toDouble(place.get("longitude"))).average().orElse(0);
            Map<String, Object> cluster = new LinkedHashMap<>();
            cluster.put("latitude", latitude);
            cluster.put("longitude", longitude);
            cluster.put("count", bucket.size());
            cluster.put("places", bucket);
            clusters.add(cluster);
        }
        return List.copyOf(clusters);
    }

    private static Double toDouble(Object value) {
        if (value instanceof Number number) return number.doubleValue();
        if (value == null) return null;
        try {
            return Double.parseDouble(String.valueOf(value));
        } catch (NumberFormatException exception) {
            return null;
        }
    }

    private Map<String, Object> discoveredAttractions(
            String city,
            String country,
            String language,
            String category,
            Double latitude,
            Double longitude,
            Double bboxSouth,
            Double bboxWest,
            Double bboxNorth,
            Double bboxEast,
            String placeId,
            int requestedLimit,
            int requestedOffset,
            boolean diagnostics) {
        return discoveredAttractions(
                city, country, language, category, latitude, longitude,
                bboxSouth, bboxWest, bboxNorth, bboxEast, placeId,
                requestedLimit, requestedOffset, diagnostics,
                "destination", null, 0);
    }

    private Map<String, Object> discoveredAttractions(
            String city,
            String country,
            String language,
            String category,
            Double latitude,
            Double longitude,
            Double bboxSouth,
            Double bboxWest,
            Double bboxNorth,
            Double bboxEast,
            String placeId,
            int requestedLimit,
            int requestedOffset,
            boolean diagnostics,
            String areaKind,
            Integer zoom,
            int minimumRate) {
        if (isBlankString(city) && isBlankString(country)
                && latitude == null && longitude == null
                && bboxSouth == null && bboxWest == null && bboxNorth == null
                && bboxEast == null && isBlankString(placeId)) {
            return curatedAttractionsPage(category, requestedLimit, requestedOffset);
        }
        Map<String, Object> cacheRequest = new LinkedHashMap<>();
        cacheRequest.put("area_kind", areaKind);
        cacheRequest.put("rev", LANDMARK_CACHE_REVISION);
        cacheRequest.put("city", city);
        cacheRequest.put("country", country);
        cacheRequest.put("lang", language);
        cacheRequest.put("category", category);
        cacheRequest.put("lat", latitude);
        cacheRequest.put("lon", longitude);
        cacheRequest.put("south", bboxSouth);
        cacheRequest.put("west", bboxWest);
        cacheRequest.put("north", bboxNorth);
        cacheRequest.put("east", bboxEast);
        cacheRequest.put("place_id", placeId);
        // Paging and diagnostics only shape the reply. Keeping them out of the
        // persistent key stops each limit/offset value from adding a new row.
        cacheRequest.put("zoom", zoom);
        cacheRequest.put("min_rate", minimumRate);
        String cacheKey = landmarkCatalogService == null
                ? null : landmarkCatalogService.cacheKey(cacheRequest);
        // Added to each reply, not to the stored one, so an updated dataset
        // reaches cached areas too.
        java.util.function.UnaryOperator<Map<String, Object>> completed = area ->
                withDataset(area, category, minimumRate == 0 && isBlankString(placeId), placeId,
                        city, latitude, longitude, bboxSouth, bboxWest, bboxNorth, bboxEast);
        Map<String, Object> staleCache = null;
        if (landmarkCatalogService != null && cacheKey != null) {
            Map<String, Object> freshCache =
                    landmarkCatalogService.cachedArea(cacheKey, false);
            if (freshCache != null) {
                return pagedArea(completed.apply(freshCache), requestedLimit, requestedOffset, diagnostics);
            }
            staleCache = landmarkCatalogService.cachedArea(cacheKey, true);
        }
        OpenTripMapAttractionService.SearchOutcome outcome;
        try {
            outcome = searchLandmarks(city, country, language, category, latitude, longitude,
                    bboxSouth, bboxWest, bboxNorth, bboxEast, placeId, staleCache);
        } catch (ResponseStatusException exception) {
            if (exception.getStatusCode().value() != 503) throw exception;
            // The provider is down: the bundled landmarks are still worth showing.
            Map<String, Object> bundled = completed.apply(emptyAttractionPage());
            if (attractionList(bundled).isEmpty()) throw exception;
            return pagedArea(bundled, requestedLimit, requestedOffset, diagnostics);
        }
        if (outcome == null) {
            return staleCache == null ? null
                    : pagedArea(completed.apply(staleCache), requestedLimit, requestedOffset, diagnostics);
        }
        List<Map<String, Object>> discovered = landmarkCatalogService == null
                ? outcome.places()
                : landmarkCatalogService.persistAndCanonicalize(outcome.places());
        if (minimumRate > 0) {
            discovered = discovered.stream()
                    .filter(place -> {
                        Double rating = toDouble(place.get("rating"));
                        return rating != null && rating >= minimumRate;
                    })
                    .toList();
        }
        Map<String, Object> response = new LinkedHashMap<>();
        response.put("attractions", List.copyOf(discovered));
        response.put("source", "opentripmap");
        response.put("providers", List.of("opentripmap"));
        response.put("dropped_by_reason", outcome.droppedByReason());
        response.put("dropped_count", outcome.droppedByReason().values().stream()
                .mapToInt(Integer::intValue).sum());
        response.put("warnings", outcome.warnings());
        response.put("candidate_count", outcome.candidateCount());
        response.put("city_found", outcome.cityFound());
        response.put("dropped_items", outcome.droppedItems().stream()
                .map(item -> {
                    Map<String, Object> rejected = new LinkedHashMap<>();
                    rejected.put("name", item.name());
                    rejected.put("id", item.id());
                    rejected.put("category", item.category());
                    rejected.put("source", item.source());
                    rejected.put("reason", item.reason());
                    return rejected;
                })
                .toList());
        if (landmarkCatalogService != null && cacheKey != null
                && !OpenTripMapAttractionService.photosPending(outcome)) {
            landmarkCatalogService.cacheArea(cacheKey, cacheRequest, response);
        }
        return pagedArea(completed.apply(response), requestedLimit, requestedOffset, diagnostics);
    }

    /**
     * The area with missing photos and landmarks from the bundled dataset, and
     * without unknown places, unless one of them was chosen.
     */
    private Map<String, Object> withDataset(
            Map<String, Object> area, String category, boolean addMissing, String chosenId,
            String city, Double latitude, Double longitude,
            Double south, Double west, Double north, Double east) {
        LandmarkDataset.Area searched = null;
        if (!isBlankString(city) || latitude != null || south != null) {
            LibyanPlaces.Place known =
                    latitude == null && south == null ? LibyanPlaces.resolve(city) : null;
            searched = new LandmarkDataset.Area(
                    known == null ? city : known.city(),
                    known == null ? latitude : (Double) known.latitude(),
                    known == null ? longitude : (Double) known.longitude(),
                    south, west, north, east);
        }
        List<Map<String, Object>> places = landmarkDataset.complete(
                attractionList(area), searched, category, addMissing).stream()
                .filter(place -> !landmarkDataset.isUnknown(place)
                        || Objects.equals(chosenId, place.get("xid")))
                .toList();
        Map<String, Object> completed = new LinkedHashMap<>(area);
        completed.put("attractions", places);
        if (!places.isEmpty()) completed.put("city_found", true);
        return completed;
    }

    /** One page of a full (unpaged) discovered-area reply, as cached. */
    @SuppressWarnings("unchecked")
    private static Map<String, Object> pagedArea(
            Map<String, Object> area, int requestedLimit, int requestedOffset,
            boolean diagnostics) {
        Map<String, Object> reply = new LinkedHashMap<>(area);
        List<Map<String, Object>> all = area.get("attractions") instanceof List<?> list
                ? (List<Map<String, Object>>) list : List.of();
        int totalCount = all.size();
        int limit = Math.min(100, Math.max(1, requestedLimit));
        int offset = Math.max(0, requestedOffset);
        List<Map<String, Object>> page = offset >= totalCount ? List.of()
                : all.subList(offset, Math.min(totalCount, offset + limit));
        reply.put("attractions", page);
        reply.put("total_count", totalCount);
        reply.put("limit", limit);
        reply.put("offset", offset);
        reply.put("has_more", offset + page.size() < totalCount);
        if (!diagnostics) reply.remove("dropped_items");
        return reply;
    }

    private Map<String, Object> curatedAttractionsPage(
            String category, int requestedLimit, int requestedOffset) {
        List<Map<String, Object>> all = curatedAttractions("", "").stream()
                .filter(place -> isBlankString(category)
                        || category.equalsIgnoreCase(String.valueOf(place.get("category"))))
                .toList();
        int limit = Math.min(100, Math.max(1, requestedLimit));
        int offset = Math.max(0, requestedOffset);
        List<Map<String, Object>> page = offset >= all.size()
                ? List.of()
                : all.subList(offset, Math.min(all.size(), offset + limit));
        Map<String, Object> response = new LinkedHashMap<>();
        response.put("attractions", page);
        response.put("source", "database");
        response.put("providers", List.of("database"));
        response.put("total_count", all.size());
        response.put("limit", limit);
        response.put("offset", offset);
        response.put("has_more", offset + page.size() < all.size());
        response.put("warnings", List.of());
        response.put("candidate_count", all.size());
        response.put("city_found", true);
        return response;
    }

    private OpenTripMapAttractionService.SearchOutcome searchLandmarks(
            String city, String country, String language, String category,
            Double latitude, Double longitude, Double south, Double west,
            Double north, Double east, String placeId, Map<String, Object> staleCache) {
        try {
            if (containsArabic(city) && !isBlankString(country)
                    && (latitude == null || longitude == null)
                    && geoapifyAirportService != null) {
                OpenTripMapAttractionService.SearchOutcome localized =
                        searchAtGeocodedCity(city, country, language, category,
                                south, west, north, east, placeId);
                if (localized != null) return localized;
            }
            OpenTripMapAttractionService.SearchOutcome outcome =
                    openTripMapAttractionService.searchAttractionsWithStatus(
                    city, country, language, category, latitude, longitude,
                    south, west, north, east, placeId);
            if (outcome.cityFound() || isBlankString(city)
                    || isBlankString(country) || geoapifyAirportService == null) {
                return outcome;
            }
            OpenTripMapAttractionService.SearchOutcome geocoded =
                    searchAtGeocodedCity(city, country, language, category,
                            south, west, north, east, placeId);
            return geocoded == null ? outcome : geocoded;
        } catch (ResponseStatusException exception) {
            if (exception.getStatusCode().value() != 503 || staleCache == null) {
                throw exception;
            }
            List<String> warnings = new ArrayList<>();
            Object previousWarnings = staleCache.get("warnings");
            if (previousWarnings instanceof List<?> values) {
                values.stream().map(String::valueOf).forEach(warnings::add);
            }
            warnings.add("OpenTripMap is unavailable; showing previously cached landmarks.");
            staleCache.put("warnings", warnings.stream().distinct().toList());
            staleCache.put("cache_stale", true);
            return null;
        }
    }

    private OpenTripMapAttractionService.SearchOutcome searchAtGeocodedCity(
            String city, String country, String language, String category,
            Double south, Double west, Double north, Double east, String placeId) {
        String countryHint = country.trim();
        String geocodeQuery = city.trim();
        if (!countryHint.matches("(?i)[a-z]{2}")) {
            // Keep a full country name attached to the city to reduce
            // ambiguous homonym resolution; never geocode an unqualified city.
            geocodeQuery += ", " + countryHint;
            countryHint = "";
        }
        GeoapifyAirportService.GeocodedPlace location =
                geoapifyAirportService.resolveLocation(geocodeQuery, countryHint);
        if (location == null) return null;
        return openTripMapAttractionService.searchAttractionsWithStatus(
                firstNonBlank(location.city(), location.name(), city),
                firstNonBlank(location.country(), country),
                language,
                category,
                location.latitude(),
                location.longitude(),
                south,
                west,
                north,
                east,
                placeId);
    }

    private static boolean containsArabic(String value) {
        return value != null && value.codePoints().anyMatch(codePoint ->
                Character.UnicodeScript.of(codePoint) == Character.UnicodeScript.ARABIC);
    }

    private static String firstNonBlank(String first, String second, String fallback) {
        if (first != null && !first.isBlank()) return first;
        if (second != null && !second.isBlank()) return second;
        return fallback;
    }

    private static String firstNonBlank(String first, String fallback) {
        return firstNonBlank(first, null, fallback);
    }

    @GetMapping("/attractions/nearby")
    public Map<String, Object> nearbyAttractions(
            @RequestParam double lat,
            @RequestParam double lng,
            @RequestParam(defaultValue = "5000") double radius,
            @RequestParam(required = false) String category,
            @RequestParam(defaultValue = "en") String lang) {
        if (!LibyaScope.contains(lat, lng)) {
            return libyaOnly(emptyAttractionPage(), "attractions");
        }
        List<Map<String, Object>> attractions =
                openTripMapAttractionService.searchNearby(
                        lat, lng, radius, category, lang);
        Map<String, Object> response = new LinkedHashMap<>();
        response.put("attractions",
                landmarkDataset.complete(attractions, null, category, false).stream()
                        .filter(place -> !landmarkDataset.isUnknown(place)).toList());
        response.put("source", "opentripmap");
        response.put("providers", List.of("opentripmap"));
        return libyaOnly(response, "attractions");
    }

    private List<Map<String, Object>> curatedAttractions(String city, String country) {
        String cityFilter = city == null ? "" : city.trim();
        String countryFilter = country == null ? "" : country.trim();
        List<Map<String, Object>> rows = jdbc.queryForList("""
                WITH country_visits AS (
                    SELECT LOWER(TRIM(split_part(related.location, ',', -1))) AS country,
                           COUNT(DISTINCT dedup.visitor_hash) AS country_visit_count
                    FROM tourist_monuments related
                    JOIN attraction_visit_dedup dedup
                        ON dedup.attraction_id = related.id
                    WHERE related.is_active = TRUE
                      AND POSITION(',' IN related.location) > 0
                    GROUP BY LOWER(TRIM(split_part(related.location, ',', -1)))
                )
                SELECT
                    monument.id,
                    monument.title,
                    monument.name_ar,
                    monument.location,
                    COALESCE(NULLIF(TRIM(split_part(monument.location, ',', 1)), ''),
                             monument.location) AS city,
                    CASE WHEN POSITION(',' IN monument.location) > 0
                         THEN TRIM(split_part(monument.location, ',', -1))
                         ELSE '' END AS country,
                    monument.category,
                    monument.category_tag,
                    monument.rating,
                    monument.review_count,
                    monument.description,
                    monument.working_hours,
                    monument.best_time_to_visit,
                    monument.entry_fee,
                    monument.image_url,
                    monument.tags::text AS tags_json,
                    COALESCE(visits.visit_count, 0) AS visit_count,
                    COALESCE(country_visits.country_visit_count, 0) AS country_visit_count
                FROM tourist_monuments monument
                LEFT JOIN attraction_visit_counts visits
                    ON visits.attraction_id = monument.id
                LEFT JOIN country_visits
                    ON POSITION(',' IN monument.location) > 0
                   AND country_visits.country =
                       LOWER(TRIM(split_part(monument.location, ',', -1)))
                WHERE monument.is_active = TRUE
                  AND NULLIF(TRIM(monument.image_url), '') IS NOT NULL
                  AND (? = '' OR LOWER(TRIM(split_part(monument.location, ',', 1))) =
                                  LOWER(TRIM(?)))
                  AND (? = '' OR (POSITION(',' IN monument.location) > 0
                      AND LOWER(TRIM(split_part(monument.location, ',', -1))) =
                          LOWER(TRIM(?))))
                ORDER BY monument.sort_order, monument.rating DESC, monument.title
                """, cityFilter, cityFilter, countryFilter, countryFilter);
        return rows.stream().map(ApiController::mapCuratedAttraction).toList();
    }

    private static Map<String, Object> mapCuratedAttraction(Map<String, Object> row) {
        Map<String, Object> place = new LinkedHashMap<>();
        String name = text(row.get("title"));
        place.put("id", row.get("id"));
        place.put("name", name);
        place.put("name_en", name);
        place.put("name_ar", row.get("name_ar"));
        place.put("city", row.get("city"));
        place.put("country", row.get("country"));
        place.put("location", row.get("location"));
        place.put("description", row.get("description"));
        place.put("category", row.get("category"));
        place.put("category_tag", row.get("category_tag"));
        place.put("rating", row.get("rating"));
        place.put("review_count", row.get("review_count"));
        place.put("visit_count", row.get("visit_count"));
        place.put("country_visit_count", row.get("country_visit_count"));
        place.put("entry_fee", row.get("entry_fee"));
        place.put("image_url", row.get("image_url"));
        // Curated records have no coordinates. Inventing (0, 0) makes the
        // country-scope filter reject valid Libyan places as outside Libya.
        place.put("latitude", null);
        place.put("longitude", null);
        place.put("opening_hours", row.get("working_hours"));
        place.put("best_time_to_visit", row.get("best_time_to_visit"));
        place.put("tags", parseAttractionTags(row.get("tags_json")));
        place.put("source_provider", "database");
        return place;
    }

    private static List<String> parseAttractionTags(Object rawTags) {
        if (rawTags == null) return List.of();
        try {
            Object parsed = JSON.readValue(String.valueOf(rawTags), Object.class);
            if (parsed instanceof List<?> values) {
                return values.stream().filter(value -> value != null)
                        .map(String::valueOf).toList();
            }
            return List.of();
        } catch (Exception exception) {
            throw new IllegalStateException("Stored attraction tags are invalid JSON", exception);
        }
    }

    private static List<Map<String, Object>> mergeCuratedAttractions(
            List<Map<String, Object>> discovered,
            List<Map<String, Object>> curated) {
        List<Map<String, Object>> merged = new ArrayList<>();
        Map<String, Map<String, Object>> byIdentity = new LinkedHashMap<>();
        for (Map<String, Object> item : discovered) {
            Map<String, Object> copy = new LinkedHashMap<>(item);
            String identity = attractionNameLocationKey(copy);
            merged.add(copy);
            if (identity != null) byIdentity.putIfAbsent(identity, copy);
        }
        for (Map<String, Object> item : curated) {
            String identity = attractionNameLocationKey(item);
            Map<String, Object> existing = identity == null ? null : byIdentity.get(identity);
            if (existing != null) {
                existing.put("visit_count", item.get("visit_count"));
                existing.put("country_visit_count", item.get("country_visit_count"));
                continue;
            }
            merged.add(item);
            if (identity != null) byIdentity.put(identity, item);
        }
        return merged;
    }

    private static String attractionNameLocationKey(Map<String, Object> place) {
        String name = normalizeAttractionText(place.getOrDefault("name", place.get("title")));
        if (name.isBlank()) return null;
        String city = normalizeAttractionText(place.get("city"));
        String country = normalizeAttractionText(place.get("country"));
        return name + "|" + city + "|" + country;
    }

    private static boolean isBlankString(String value) {
        return value == null || value.isBlank();
    }

    private static String normalizeAttractionText(Object value) {
        String text = value == null ? "" : String.valueOf(value).trim().toLowerCase(Locale.ROOT);
        return Normalizer.normalize(text, Normalizer.Form.NFD)
                .replaceAll("\\p{M}+", "")
                .replaceAll("[^\\p{L}\\p{N}]+", " ")
                .trim();
    }

    @PostMapping("/attractions/{id}/visits")
    @Transactional
    public Map<String, Object> recordAttractionVisit(
            @PathVariable String id,
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        String visitorId = text(body.get("visitor_id")).trim();
        if (id.isBlank() || id.length() > 64
                || !visitorId.matches("^[a-f0-9]{32}$")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid place visit details");
        }
        Boolean active = jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM tourist_monuments WHERE id = ? AND is_active = TRUE)",
                Boolean.class, id);
        if (!Boolean.TRUE.equals(active)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Place not found");
        }
        // The visitor id is chosen by the client, so it cannot bound counting on
        // its own. Visits are limited per signed-in user or client address, and
        // one client counts at most a few visits per place.
        Object authUserId = request.getAttribute("authUserId");
        String client = authUserId instanceof Number number
                ? "user:" + number.longValue()
                : "addr:" + text(request.getRemoteAddr());
        if (!visitClientLimiter.tryAcquire(client)) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS, "Too many place visits; try again shortly");
        }
        if (!visitClientLimiter.mayCount(client, id)) {
            return Map.of("counted", false);
        }
        if (!visitBurstRateLimiter.tryAcquire()) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS, "Too many place visits; try again shortly");
        }

        String visitorHash = authUserId instanceof Number
                ? sha256(client) : sha256(client + "|" + visitorId);
        jdbc.update("""
                DELETE FROM attraction_visit_dedup
                WHERE counted_at < NOW() - INTERVAL '48 hours'
                """);
        int inserted = jdbc.update("""
                INSERT INTO attraction_visit_dedup (attraction_id, visitor_hash)
                VALUES (?, ?)
                ON CONFLICT (attraction_id, visitor_hash) DO NOTHING
                """, id, visitorHash);
        if (inserted > 0) {
            visitClientLimiter.recordCounted(client, id);
            jdbc.update("""
                    INSERT INTO attraction_visit_counts (attraction_id, visit_count)
                    VALUES (?, 1)
                    ON CONFLICT (attraction_id)
                    DO UPDATE SET visit_count = attraction_visit_counts.visit_count + 1
                    """, id);
        }
        return Map.of("counted", inserted > 0);
    }

    /**
     * Per-client visit limits held in memory: a token bucket per client and a
     * cap on counted visits per client and place within the dedup window.
     * Both maps are bounded and simply reset when they grow too large.
     */
    static final class VisitClientLimiter {
        private static final int MAX_CLIENTS = 20_000;
        private static final int BUCKET = 10;
        private static final long REFILL_NANOS = TimeUnit.MINUTES.toNanos(1) / BUCKET;
        static final int MAX_COUNTED_PER_PLACE = 3;
        private static final long WINDOW_NANOS = TimeUnit.HOURS.toNanos(48);

        private final Map<String, long[]> buckets = new java.util.HashMap<>();
        private final Map<String, long[]> counted = new java.util.HashMap<>();

        synchronized boolean tryAcquire(String client) {
            if (buckets.size() > MAX_CLIENTS) buckets.clear();
            long now = System.nanoTime();
            long[] state = buckets.computeIfAbsent(client, key -> new long[] {BUCKET, now});
            long refilled = Math.max(0, now - state[1]) / REFILL_NANOS;
            if (refilled > 0) {
                state[0] = Math.min(BUCKET, state[0] + refilled);
                state[1] = now;
            }
            if (state[0] < 1) return false;
            state[0]--;
            return true;
        }

        synchronized boolean mayCount(String client, String placeId) {
            long[] state = counted.get(client + "|" + placeId);
            return state == null || System.nanoTime() - state[1] > WINDOW_NANOS
                    || state[0] < MAX_COUNTED_PER_PLACE;
        }

        synchronized void recordCounted(String client, String placeId) {
            if (counted.size() > MAX_CLIENTS) counted.clear();
            long now = System.nanoTime();
            long[] state = counted.computeIfAbsent(client + "|" + placeId, key -> new long[] {0, now});
            if (now - state[1] > WINDOW_NANOS) {
                state[0] = 0;
                state[1] = now;
            }
            state[0]++;
        }
    }

    /** At most a fixed number of events per key in any rolling hour, in memory. */
    static final class HourlyLimiter {
        private final long windowNanos;
        private final int limit;
        private final Map<String, java.util.ArrayDeque<Long>> events = new java.util.HashMap<>();

        HourlyLimiter(int limit) {
            this(limit, Duration.ofHours(1));
        }

        HourlyLimiter(int limit, Duration window) {
            this.limit = limit;
            this.windowNanos = window.toNanos();
        }

        synchronized boolean tryAcquire(String key) {
            if (events.size() > 20_000) events.clear();
            long now = System.nanoTime();
            java.util.ArrayDeque<Long> times =
                    events.computeIfAbsent(key, ignored -> new java.util.ArrayDeque<>());
            while (!times.isEmpty() && now - times.peekFirst() > windowNanos) times.pollFirst();
            if (times.size() >= limit) return false;
            times.addLast(now);
            return true;
        }
    }

    private void recordResetGuessFailure(String client) {
        resetGuessLimiter.recordFailure(client);
        sharedAcquire("reset-guess", client, ResetGuessLimiter.WINDOW,
                ResetGuessLimiter.MAX_FAILURES);
    }

    /** Wrong reset-code guesses allowed per client address in a rolling window. */
    static final class ResetGuessLimiter {
        static final int MAX_FAILURES = 10;
        static final Duration WINDOW = Duration.ofMinutes(15);
        private static final long WINDOW_NANOS = WINDOW.toNanos();
        private final Map<String, java.util.ArrayDeque<Long>> failures = new java.util.HashMap<>();
        private final int limit;

        ResetGuessLimiter() {
            this(MAX_FAILURES);
        }

        ResetGuessLimiter(int limit) {
            this.limit = limit;
        }

        synchronized boolean allowed(String client) {
            java.util.ArrayDeque<Long> times = failures.get(client);
            if (times == null) return true;
            long cutoff = System.nanoTime() - WINDOW_NANOS;
            while (!times.isEmpty() && times.peekFirst() < cutoff) times.pollFirst();
            return times.size() < limit;
        }

        synchronized void recordFailure(String client) {
            if (failures.size() > 20_000) failures.clear();
            failures.computeIfAbsent(client, key -> new java.util.ArrayDeque<>())
                    .addLast(System.nanoTime());
        }
    }

    private static final class VisitBurstRateLimiter {
        private static final int CAPACITY = 600;
        private static final double REFILL_TOKENS_PER_NANO =
                (double) CAPACITY / TimeUnit.MINUTES.toNanos(1);

        private double availableTokens = CAPACITY;
        private long lastRefillNanos = System.nanoTime();

        synchronized boolean tryAcquire() {
            long now = System.nanoTime();
            long elapsedNanos = Math.max(0, now - lastRefillNanos);
            availableTokens = Math.min(
                    CAPACITY, availableTokens + elapsedNanos * REFILL_TOKENS_PER_NANO);
            lastRefillNanos = now;
            if (availableTokens < 1) {
                return false;
            }
            availableTokens -= 1;
            return true;
        }
    }

    private static String sha256(String value) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException exception) {
            throw new IllegalStateException("SHA-256 is not available", exception);
        }
    }

    private static List<String> parseHighlights(Object raw) {
        if (raw instanceof List<?> list) {
            return list.stream().map(Object::toString).toList();
        }
        if (raw == null) return List.of();
        try {
            return JSON.readValue(
                    raw.toString(),
                    JSON.getTypeFactory().constructCollectionType(List.class, String.class));
        } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
            return List.of();
        }
    }

    @GetMapping("/trips")
    public Map<String, Object> trips(HttpServletRequest request) {
        long userId = requireUserId(request);
        List<Map<String, Object>> rows = jdbc.queryForList("""
            SELECT trips.*,
                   details ->> 'arrival_date' AS arrival_date,
                   details ->> 'source' AS source,
                   details ->> 'price_currency' AS price_currency,
                   details ->> 'booking_currency' AS booking_currency,
                   details ->> 'booking_display_amount' AS booking_display_amount,
                   details ->> 'is_simulated' AS is_simulated,
                   ARRAY(SELECT jsonb_array_elements_text(COALESCE(
                       details -> 'selected_seats', details -> 'seat_numbers',
                       '[]'::jsonb))) AS selected_seats,
                   ARRAY(SELECT jsonb_array_elements_text(COALESCE(
                       details -> 'extras', '[]'::jsonb))) AS extras,
                   details ->> 'refund_status' AS refund_status,
                   details ->> 'refund_method' AS refund_method
            FROM trips WHERE user_id = ? ORDER BY created_at DESC
            """, userId);
        return Map.of("trips", rows.stream()
                .map(ApiController::normalizeTripHistoryRow)
                .toList());
    }

    @PostMapping("/trips")
    @Transactional
    public ResponseEntity<?> createTrip(@RequestBody Map<String, Object> body, HttpServletRequest request) {
        long userId = requireUserId(request);
        Long paymentAttemptId = lockSuccessfulPaymentAttempt(body, userId);
        String originCode = required(body, "origin_code");
        String originCity = required(body, "origin_city");
        String destinationCode = required(body, "destination_code");
        String destinationCity = required(body, "destination_city");
        OffsetDateTime departure = dateTime(required(body, "departure_date"));
        OffsetDateTime arrival = dateTime(required(body, "arrival_date"));
        OffsetDateTime returnDate = nullableFlightDateTime(body.get("return_date"));
        if (!arrival.isAfter(departure)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "arrival_date must be after departure_date");
        }
        if (returnDate != null && returnDate.isBefore(departure)) {
            throw new ResponseStatusException(
                HttpStatus.UNPROCESSABLE_ENTITY, "return_date must not be before departure_date");
        }
        int passengerCount = integer(body.get("passenger_count"), 1);
        if (passengerCount < 1) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "passenger_count must be at least 1");
        }
        String flightNumber = required(body, "flight_number");
        // A partner flight is sold seat by seat, priced for every traveller
        // and cabin, only through POST /bookings/confirm. This endpoint used
        // to price one economy seat yet reserve passenger_count seats in any
        // seat_class, so it now records the customer's own flights only.
        if (!text(body.get("partner_listing_id")).isBlank()) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "Partner flights are booked with seat selection at /bookings/confirm");
        }
        BigDecimal price = nonNegativePrice(body.get("price"));
        Map<String, Object> providerDetails = new java.util.HashMap<>();
        String bookingCurrency = value(body, "booking_currency", "USD")
                .trim().toUpperCase(Locale.ROOT);
        if (!bookingCurrency.matches("[A-Z]{3}")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid booking_currency");
        }
        BigDecimal bookingDisplayAmount = body.get("booking_display_amount") == null
                ? price : decimal(body.get("booking_display_amount"));
        if (bookingDisplayAmount.signum() < 0) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid booking_display_amount");
        }
        providerDetails.put("booking_currency", bookingCurrency);
        providerDetails.put("booking_display_amount", bookingDisplayAmount);
        List<Map<String, Object>> tripPassengers =
                validatedPassengers(body.get("passengers"), -1);
        if (!tripPassengers.isEmpty()) {
            providerDetails.put(PassportDataController.SEALED_PASSENGERS,
                    PassportDataController.seal(passportEncryption, userId, tripPassengers));
        }
        String providerDetailsJson = JSON.valueToTree(providerDetails).toString();
        jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR UPDATE", userId);
        if (hasFlightScheduleConflict(userId, departure, arrival, returnDate)) {
            return ResponseEntity.status(HttpStatus.CONFLICT)
                    .body(Map.of("message", "FLIGHT_SCHEDULE_CONFLICT"));
        }
        long id = insert("""
                INSERT INTO trips (user_id, title, destination, origin_code, origin_city, destination_code,
                destination_city, departure_date, return_date, flight_number, airline, airline_logo_url,
                is_direct, seat_class, price, booking_ref, status, details, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, jsonb_build_object('arrival_date', ?, 'passenger_count', ?) || ?::jsonb, NOW(), NOW())
                """, userId,
                originCity + " to " + destinationCity, destinationCity, originCode, originCity,
                destinationCode, destinationCity, departure,
                returnDate,
                flightNumber, body.get("airline"), body.get("airline_logo_url"), bool(body.get("is_direct"), true),
                value(body, "seat_class", "Economy"), price, body.get("booking_ref"),
                "upcoming", arrival.toString(), passengerCount, providerDetailsJson);
        requirePaymentCovers(paymentAttemptId, price, true);
        if (paymentAttemptId != null) {
            linkPaymentAttemptToTrip(paymentAttemptId, userId, id);
        }
        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of("trip", tripRow(id)));
    }

    @GetMapping("/flights/{flightId}/seats")
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Map<String, Object> flightSeats(
            @PathVariable long flightId,
            HttpServletRequest request) {
        requireUserId(request);
        Map<String, Object> listing = flightListing(flightId, false);
        List<String> occupied = occupiedFlightSeats(flightId);
        Integer holds = activeFlightSeatHolds(flightId);
        return FlightSeatConfiguration.response(listing, occupied, holds == null ? 0 : holds);
    }

    @PostMapping("/flights/{flightId}/seats/reserve")
    @Transactional
    public Map<String, Object> reserveFlightSeatSelection(
            @PathVariable long flightId,
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        // Seats are held before the customer pays. Without the key the booking
        // would fail after the payment, so it stops here.
        if (passportEncryption != null) passportEncryption.requireAvailable();
        Map<String, Object> listing = flightListing(flightId, true);
        List<String> seats = validatedFlightSeats(body.get("seats"), listing);
        // Holds are unpaid, so each account may hold at most MAX_HELD_SEATS
        // seats across all flights and renew a selection only a few times an
        // hour; otherwise holds could be renewed forever to block a flight.
        if (!seatHoldLimiter.tryAcquire("hold:" + userId)
                || !sharedAcquire("seat-hold", Long.toString(userId), Duration.ofHours(1),
                        SEAT_HOLDS_PER_HOUR)) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS, "Too many seat selections; try again later");
        }
        Integer heldElsewhere = jdbc.queryForObject("""
                SELECT COUNT(*) FROM flight_seat_holds
                WHERE user_id = ? AND status = 'reserved' AND expires_at > NOW()
                  AND flight_listing_id <> ?
                """, Integer.class, userId, flightId);
        if ((heldElsewhere == null ? 0 : heldElsewhere) + seats.size() > MAX_HELD_SEATS) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Finish or release your other seat selections first");
        }

        // Row-level security hides other customers' holds, so expired holds
        // are released through a database function that sees all of them.
        jdbc.queryForObject("SELECT public.zentrip_release_expired_seat_holds(?)",
                Integer.class, flightId);
        jdbc.update("""
                DELETE FROM flight_seat_holds
                WHERE flight_listing_id = ? AND user_id = ? AND status = 'reserved'
                """, flightId, userId);

        Set<String> occupied = new LinkedHashSet<>(occupiedFlightSeats(flightId));
        if (seats.stream().anyMatch(occupied::contains)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "One or more selected seats are already taken");
        }
        int activeHolds = activeFlightSeatHolds(flightId);
        int availableSeats = integer(listing.get("seats_available"), 0);
        if (availableSeats < activeHolds + seats.size()) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Not enough seats remain on this flight");
        }

        for (String seat : seats) {
            jdbc.update("""
                    INSERT INTO flight_seat_holds
                        (flight_listing_id, user_id, seat_number, status, expires_at, created_at, updated_at)
                    VALUES (?, ?, ?, 'reserved', NOW() + INTERVAL '15 minutes', NOW(), NOW())
                    """, flightId, userId, seat);
        }
        return Map.of(
                "occupied_seats", occupiedFlightSeats(flightId),
                "expires_in_seconds", 900);
    }

    @DeleteMapping("/flights/{flightId}/seats/reserve")
    @Transactional
    public Map<String, Object> releaseFlightSeatSelection(
            @PathVariable long flightId,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        flightListing(flightId, false);
        int released = jdbc.update("""
                DELETE FROM flight_seat_holds
                WHERE flight_listing_id = ? AND user_id = ? AND status = 'reserved'
                """, flightId, userId);
        return Map.of("released", released > 0);
    }

    @PostMapping("/bookings/confirm")
    @Transactional
    public ResponseEntity<?> confirmFlightBooking(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        return flightBooking(requireUserId(request), body, false);
    }

    /**
     * Books a flight that is part of a Scoutly AI travel package. Same rules
     * and pricing as {@code /bookings/confirm}; the package pays once and
     * sends one notification, so neither happens here.
     */
    public ResponseEntity<?> flightBookingForPackage(long userId, Map<String, Object> body) {
        return flightBooking(userId, body, true);
    }

    private ResponseEntity<?> flightBooking(
            long userId, Map<String, Object> body, boolean partOfPackage) {
        long flightId;
        try {
            flightId = Long.parseLong(required(body, "flight_id"));
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid flight_id");
        }
        Map<String, Object> listing = flightListing(flightId, true);
        List<String> seats = validatedFlightSeats(body.get("seats"), listing);
        String packageOfferId = text(body.get("offer_id")).trim();
        Map<String, Object> packageOffer = packageOfferId.isEmpty()
                ? null : packageOfferForFlight(packageOfferId, flightId);
        List<String> extras = validatedFlightExtras(body.get("extras"));
        String seatClass = value(body, "seat_class", "economy")
                .trim().toLowerCase(Locale.ROOT);
        if (!Set.of("economy", "business", "first").contains(seatClass)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Unsupported seat_class");
        }

        if (!partOfPackage) {
            ResponseEntity<?> existingConfirmation =
                    existingSeatConfirmation(flightId, userId, seats);
            if (existingConfirmation != null) return existingConfirmation;
        }
        Long paymentAttemptId = partOfPackage
                ? null : lockSuccessfulPaymentAttempt(body, userId);

        for (String seat : seats) {
            List<String> held = jdbc.queryForList("""
                    SELECT seat_number FROM flight_seat_holds
                    WHERE flight_listing_id = ? AND user_id = ? AND seat_number = ?
                      AND status = 'reserved' AND expires_at > NOW()
                    FOR UPDATE
                    """, String.class, flightId, userId, seat);
            if (held.size() != 1) {
                throw new ResponseStatusException(
                        HttpStatus.CONFLICT, "Seat reservation expired. Please select seats again.");
            }
        }

        Map<String, Object> attributes = flightAttributes(listing.get("attributes"));
        String originCode = requiredAttribute(attributes, "origin_code");
        String originCity = requiredAttribute(attributes, "origin_city");
        String destinationCode = requiredAttribute(attributes, "destination_code");
        String destinationCity = requiredAttribute(attributes, "destination_city");
        OffsetDateTime departure = dateTime(
                requiredAttribute(attributes, "departure_time"));
        OffsetDateTime arrival = dateTime(
                requiredAttribute(attributes, "arrival_time"));
        OffsetDateTime returnDate = nullableFlightDateTime(body.get("return_date"));
        if (!arrival.isAfter(departure)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Flight arrival must follow departure");
        }
        if (returnDate != null && returnDate.isBefore(departure)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "return_date must not precede departure_date");
        }

        jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR UPDATE", userId);
        if (hasFlightScheduleConflict(userId, departure, arrival, returnDate)) {
            return ResponseEntity.status(HttpStatus.CONFLICT)
                    .body(Map.of("message", "FLIGHT_SCHEDULE_CONFLICT"));
        }

        BigDecimal baseFare = flightFare(listing, seatClass);
        BigDecimal seatFees = BigDecimal.valueOf(
                seats.stream().filter(seat -> isPremiumSeat(seat, listing)).count())
                .multiply(FlightSeatConfiguration.LEGROOM_FEE);
        BigDecimal extraFees = extras.stream()
                .map(ApiController::flightExtraPrice)
                .reduce(BigDecimal.ZERO, BigDecimal::add);
        BigDecimal totalPrice = baseFare.multiply(BigDecimal.valueOf(seats.size()))
                .add(seatFees)
                .add(extraFees)
                .multiply(BigDecimal.ONE.add(FlightSeatConfiguration.TAX_RATE))
                .add(FlightSeatConfiguration.BOOKING_FEE)
                .setScale(2, RoundingMode.HALF_UP);
        BigDecimal packageStayTotal = BigDecimal.ZERO;
        if (packageOffer != null) {
            BigDecimal hotelNightly = decimal(packageOffer.get("hotel_price_per_night"));
            int nights = integer(packageOffer.get("duration_nights"), 1);
            packageStayTotal = hotelNightly
                    .multiply(BigDecimal.valueOf((long) nights * seats.size()))
                    .setScale(2, RoundingMode.HALF_UP);
            OffsetDateTime stayEnd = departure.plusDays(nights);
            if (hasBookingScheduleConflict(
                    userId, "package", text(packageOffer.get("title")), departure, stayEnd)) {
                return ResponseEntity.status(HttpStatus.CONFLICT)
                        .body(Map.of("message", "BOOKING_SCHEDULE_CONFLICT"));
            }
            totalPrice = totalPrice.add(packageStayTotal)
                    .setScale(2, RoundingMode.HALF_UP);
        }
        String bookingCurrency = value(body, "booking_currency", "USD")
                .trim().toUpperCase(Locale.ROOT);
        if (!bookingCurrency.matches("[A-Z]{3}")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid booking_currency");
        }
        BigDecimal bookingDisplayAmount = body.get("booking_display_amount") == null
                ? totalPrice : decimal(body.get("booking_display_amount"));
        if (bookingDisplayAmount.signum() < 0) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid booking_display_amount");
        }

        reserveFlightSeats(flightId, seats.size());
        String reference = "ZT-" + UUID.randomUUID().toString()
                .substring(0, 8).toUpperCase(Locale.ROOT);
        String airline = text(listing.get("partner_name"));
        String flightNumber = value(attributes.get("flight_number"), "");
        String airlineLogoUrl = text(attributes.get("airline_logo_url"));
        boolean isDirect = bool(attributes.get("is_direct"), true);
        String seatClassLabel = Character.toUpperCase(seatClass.charAt(0))
                + seatClass.substring(1);
        Map<String, Object> details = new LinkedHashMap<>();
        details.put("arrival_date", arrival.toString());
        details.put("passenger_count", seats.size());
        details.put("seat_numbers", seats);
        details.put("extras", extras);
        List<Map<String, Object>> passengers =
                validatedPassengers(body.get("passengers"), seats.size());
        if (!passengers.isEmpty()) {
            details.put(PassportDataController.SEALED_PASSENGERS,
                    PassportDataController.seal(passportEncryption, userId, passengers));
        }
        details.put("booking_currency", bookingCurrency);
        details.put("booking_display_amount", bookingDisplayAmount);
        if (packageOffer != null) {
            details.put("offer_id", packageOfferId);
            details.put("package_title", text(packageOffer.get("title")));
            details.put("hotel_price_per_night",
                    decimal(packageOffer.get("hotel_price_per_night")));
            details.put("package_nights",
                    integer(packageOffer.get("duration_nights"), 1));
            details.put("hotel_total", packageStayTotal);
        }
        String detailsJson;
        try {
            detailsJson = JSON.writeValueAsString(details);
        } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
            throw new IllegalStateException("Could not encode flight booking details", exception);
        }

        long tripId = insert("""
                INSERT INTO trips
                    (user_id, partner_id, partner_listing_id, title, destination,
                     origin_code, origin_city, destination_code, destination_city,
                     departure_date, return_date, flight_number, airline, airline_logo_url,
                     is_direct, seat_class, price, booking_ref, status, details, created_at, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'upcoming',
                        CAST(? AS JSON), NOW(), NOW())
                """,
                userId, number(listing.get("partner_id")), flightId,
                originCity + " to " + destinationCity, destinationCity,
                originCode, originCity, destinationCode, destinationCity,
                departure,
                returnDate,
                flightNumber, airline,
                airlineLogoUrl.isBlank() ? null : airlineLogoUrl,
                isDirect, seatClassLabel, totalPrice, reference, detailsJson);
        Long packageBookingId = null;
        if (packageOffer != null) {
            Map<String, Object> packageDetails = new LinkedHashMap<>();
            packageDetails.put("trip_id", tripId);
            packageDetails.put("offer_id", packageOfferId);
            packageDetails.put("flight_listing_id", flightId);
            packageDetails.put("airline", airline);
            packageDetails.put("flight_number", flightNumber);
            packageDetails.put("seats", seats);
            packageDetails.put("seat_class", seatClassLabel);
            packageDetails.put("hotel_price_per_night",
                    decimal(packageOffer.get("hotel_price_per_night")));
            packageDetails.put("duration_nights",
                    integer(packageOffer.get("duration_nights"), 1));
            packageDetails.put("hotel_total", packageStayTotal);
            packageDetails.put("image_url", packageOffer.get("image_url"));
            packageDetails.put("start_date", departure.toString());
            packageDetails.put("end_date", departure.plusDays(
                    integer(packageOffer.get("duration_nights"), 1)).toString());
            String packageDetailsJson;
            try {
                packageDetailsJson = JSON.writeValueAsString(packageDetails);
            } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
                throw new IllegalStateException(
                        "Could not encode package booking details", exception);
            }
            packageBookingId = insert("""
                    INSERT INTO bookings
                        (user_id, partner_id, partner_listing_id, trip_id, type, status,
                         total_amount, title, subtitle, "date", price, ref_code, details,
                         created_at, updated_at)
                    VALUES (?, ?, ?, ?, 'package', 'upcoming', ?, ?, ?, ?, ?, ?,
                            CAST(? AS JSONB), NOW(), NOW())
                    """,
                    userId,
                    number(listing.get("partner_id")),
                    flightId,
                    tripId,
                    totalPrice,
                    text(packageOffer.get("title")),
                    text(packageOffer.get("location")) + ", "
                            + text(packageOffer.get("country")),
                    departure,
                    totalPrice,
                    reference,
                    packageDetailsJson);
        }
        requirePaymentCovers(paymentAttemptId, totalPrice, !partOfPackage);
        if (paymentAttemptId != null) {
            linkPaymentAttemptToTrip(paymentAttemptId, userId, tripId);
        }
        String confirmationSql = """
                UPDATE flight_seat_holds
                SET status = 'confirmed', booking_ref = ?, trip_id = ?, updated_at = NOW()
                WHERE flight_listing_id = ? AND user_id = ? AND seat_number IN (%s)
                  AND status = 'reserved' AND expires_at > NOW()
                """.formatted(String.join(",", java.util.Collections.nCopies(seats.size(), "?")));
        int confirmed = jdbc.update(
                confirmationSql,
                buildSeatConfirmationArgs(reference, tripId, flightId, userId, seats));
        if (confirmed != seats.size()) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Seat reservation expired during confirmation");
        }

        String flightRoute = originCity + " to " + destinationCity;
        String flightRouteArabic = "من " + originCity + " إلى " + destinationCity;
        String notificationTitle = packageOffer == null
                ? "Flight booking confirmed" : "Travel package booking confirmed";
        String notificationTitleArabic = packageOffer == null
                ? "تم تأكيد حجز الرحلة" : "تم تأكيد حجز الباقة السياحية";
        String notificationMessage = packageOffer == null
                ? "Your flight " + flightRoute + " is confirmed. Reference: " + reference + "."
                : "Your package " + text(packageOffer.get("title"))
                        + " and flight " + flightRoute
                        + " are confirmed. Reference: " + reference + ".";
        String notificationMessageArabic = packageOffer == null
                ? "تم تأكيد رحلتك " + flightRouteArabic + ". رقم الحجز: " + reference + "."
                : "تم تأكيد باقتك " + text(packageOffer.get("title"))
                        + " ورحلتك " + flightRouteArabic
                        + ". رقم الحجز: " + reference + ".";
        if (!partOfPackage) insertUserNotification(
                userId,
                (packageOffer == null ? "flight-booking:" + tripId
                        : "package-booking:" + packageBookingId),
                "booking",
                notificationTitle,
                notificationTitleArabic,
                notificationMessage,
                notificationMessageArabic,
                packageOffer == null ? "trip" : "booking",
                packageOffer == null ? tripId : packageBookingId,
                reference);

        Map<String, Object> booking = new LinkedHashMap<>();
        booking.put("reference", reference);
        booking.put("seats", seats);
        booking.put("extras", extras);
        booking.put("total_price", totalPrice);
        if (packageBookingId != null) {
            booking.put("package_booking_id", packageBookingId);
            booking.put("hotel_total", packageStayTotal);
        }
        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of(
                "booking", booking,
                "trip", tripRow(tripId),
                "trip_id", tripId));
    }

    private Map<String, Object> packageOfferForFlight(String offerId, long flightId) {
        if (!OfferSchema.hasFlightLinkColumn(jdbc)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT,
                    "Apply migration 20261107_offer_flight_link.sql before booking a linked offer");
        }
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT id, title, location, country, image_url,
                       hotel_price_per_night, duration_nights, flight_listing_id
                FROM offers
                WHERE id = ? AND is_active = TRUE
                """, offerId);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND, "Travel offer is unavailable");
        }
        Map<String, Object> offer = rows.getFirst();
        Object linkedFlight = offer.get("flight_listing_id");
        if (!(linkedFlight instanceof Number number)
                || number.longValue() != flightId) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "The selected flight is not linked to this offer");
        }
        return offer;
    }

    private ResponseEntity<?> existingSeatConfirmation(
            long flightId,
            long userId,
            List<String> seats) {
        String sql = """
                SELECT h.seat_number, h.trip_id, t.booking_ref, t.price, t.details
                FROM flight_seat_holds h
                JOIN trips t ON t.id = h.trip_id AND t.user_id = h.user_id
                WHERE h.flight_listing_id = ? AND h.user_id = ?
                  AND h.seat_number IN (%s) AND h.status = 'confirmed'
                FOR UPDATE
                """.formatted(String.join(",", java.util.Collections.nCopies(seats.size(), "?")));
        List<Object> args = new ArrayList<>();
        args.add(flightId);
        args.add(userId);
        args.addAll(seats);
        List<Map<String, Object>> rows = jdbc.queryForList(sql, args.toArray());
        if (rows.isEmpty()) return null;
        if (rows.size() != seats.size()) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Some selected seats are already booked");
        }

        Map<String, Object> existing = rows.getFirst();
        String tripId = text(existing.get("trip_id"));
        Set<String> confirmedSeats = new LinkedHashSet<>();
        for (Map<String, Object> row : rows) {
            if (!tripId.equals(text(row.get("trip_id")))
                    || !text(existing.get("booking_ref"))
                            .equals(text(row.get("booking_ref")))) {
                throw new ResponseStatusException(
                        HttpStatus.CONFLICT, "Selected seats belong to different bookings");
            }
            confirmedSeats.add(text(row.get("seat_number")));
        }
        if (!confirmedSeats.equals(new LinkedHashSet<>(seats))) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Selected seats do not match the confirmed booking");
        }

        long existingTripId = number(existing.get("trip_id"));
        Map<String, Object> existingDetails = flightAttributes(existing.get("details"));
        Object existingExtras = existingDetails.get("extras");
        return ResponseEntity.ok(Map.of(
                "booking", Map.of(
                        "reference", text(existing.get("booking_ref")),
                        "seats", seats,
                        "total_price", decimal(existing.get("price")),
                        "extras", existingExtras instanceof List<?> ? existingExtras : List.of()),
                "trip", tripRow(existingTripId),
                "trip_id", existingTripId));
    }

    private Map<String, Object> flightListing(long flightId, boolean lock) {
        if (lock) {
            jdbc.queryForObject(
                    "SELECT public.zentrip_lock_flight_listing(?)",
                    Boolean.class,
                    flightId);
        }
        String sql = """
                SELECT l.id, l.partner_id, l.title, l.city, l.price, l.attributes,
                       p.name AS partner_name
                FROM partner_listings l
                JOIN partners p ON p.id = l.partner_id AND p.status = 'active'
                WHERE l.id = ? AND l.type = 'flight' AND l.active = TRUE
                """;
        List<Map<String, Object>> rows = jdbc.queryForList(sql, flightId);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND, "Flight listing not found");
        }
        Map<String, Object> listing = new LinkedHashMap<>(rows.getFirst());
        Map<String, Object> attributes = flightAttributes(listing.get("attributes"));
        String seatLayout = normalizedSeatLayout(attributes);
        int defaultRows = seatLayout.startsWith("2-") ? 16 : 30;
        int rowCount = integer(
                attributes.get("seat_rows"),
                integer(attributes.get("row_count"), defaultRows));
        if (rowCount < 1 || rowCount > AircraftCatalog.MAX_ROWS) {
            throw new ResponseStatusException(
                    HttpStatus.INTERNAL_SERVER_ERROR, "Invalid seat row configuration");
        }
        int seatsAvailable = integer(attributes.get("seats_available"), 0);
        listing.put("attributes", attributes);
        listing.put("seat_layout", seatLayout);
        listing.put("row_count", rowCount);
        listing.put("seats_available", seatsAvailable);
        return listing;
    }

    private Map<String, Object> flightAttributes(Object raw) {
        if (raw instanceof Map<?, ?> rawMap) {
            Map<String, Object> attributes = new LinkedHashMap<>();
            rawMap.forEach((key, value) -> attributes.put(text(key), value));
            return attributes;
        }
        if (raw == null || text(raw).isBlank()) return new LinkedHashMap<>();
        try {
            return JSON.readValue(
                    text(raw), new TypeReference<Map<String, Object>>() {});
        } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
            throw new IllegalStateException("Could not read flight listing attributes", exception);
        }
    }

    private static String normalizedSeatLayout(Map<String, Object> attributes) {
        String raw = value(
                attributes.get("seat_layout"),
                value(attributes.get("seat_configuration"),
                        value(attributes.get("aircraft_layout"), "3-3")));
        String normalized = AircraftCatalog.normalizeLayout(raw);
        if (!AircraftCatalog.isSupportedLayout(normalized)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Unsupported flight seat layout");
        }
        return normalized;
    }

    private List<String> validatedFlightSeats(
            Object rawSeats,
            Map<String, Object> listing) {
        if (!(rawSeats instanceof List<?> values) || values.isEmpty() || values.size() > 9) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Select between one and nine seats");
        }
        List<String> letters = AircraftCatalog.lettersFor(text(listing.get("seat_layout")));
        int rowCount = integer(listing.get("row_count"), 30);
        Set<String> unique = new LinkedHashSet<>();
        for (Object value : values) {
            String seat = text(value).trim().toUpperCase(Locale.ROOT);
            java.util.regex.Matcher matcher =
                    java.util.regex.Pattern.compile("^([1-9][0-9]?)([A-Z])$")
                            .matcher(seat);
            if (!matcher.matches()) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "Invalid seat number");
            }
            int row = Integer.parseInt(matcher.group(1));
            if (row > rowCount || !letters.contains(matcher.group(2))) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY,
                        "Seat does not exist in this aircraft layout");
            }
            if (!unique.add(seat)) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "Duplicate seat number");
            }
        }
        List<String> seats = new ArrayList<>(unique);
        seats.sort(String::compareTo);
        return seats;
    }

    private static List<String> validatedFlightExtras(Object rawExtras) {
        if (rawExtras == null) return List.of();
        if (!(rawExtras instanceof List<?> values) || values.size() > 2) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid flight extras");
        }
        Set<String> validExtras = Set.of("extra_baggage", "flexible_ticket");
        Set<String> selected = new LinkedHashSet<>();
        for (Object value : values) {
            String extra = text(value).trim().toLowerCase(Locale.ROOT);
            if (!validExtras.contains(extra) || !selected.add(extra)) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "Unsupported or duplicate flight extra");
            }
        }
        return List.copyOf(selected);
    }

    private static BigDecimal flightExtraPrice(String extra) {
        return FlightSeatConfiguration.EXTRAS.getOrDefault(extra, BigDecimal.ZERO);
    }

    /**
     * Every confirmed or live-reserved seat of the flight, from all customers.
     * A plain query on flight_seat_holds would return only the caller's own
     * holds under row-level security; the database function returns seat
     * numbers for the whole flight without saying who holds them.
     */
    private List<String> occupiedFlightSeats(long flightId) {
        return jdbc.queryForList(
                "SELECT seat_number FROM public.zentrip_flight_seat_occupancy(?)",
                String.class, flightId);
    }

    private int activeFlightSeatHolds(long flightId) {
        Integer holds = jdbc.queryForObject("""
                SELECT COUNT(*) FROM public.zentrip_flight_seat_occupancy(?)
                WHERE status = 'reserved'
                """, Integer.class, flightId);
        return holds == null ? 0 : holds;
    }

    private BigDecimal flightFare(Map<String, Object> listing, String seatClass) {
        Map<String, Object> attributes = flightAttributes(listing.get("attributes"));
        BigDecimal fare = seatClass.equals("economy")
                ? decimal(listing.get("price"))
                : FlightSeatConfiguration.classPrice(
                        listing.get("price"), attributes.get(seatClass + "_price"), seatClass);
        if (fare == null || fare.signum() <= 0) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "The selected cabin fare is unavailable");
        }
        return fare;
    }

    private boolean isPremiumSeat(String seat, Map<String, Object> listing) {
        int row = Integer.parseInt(seat.substring(0, seat.length() - 1));
        return FlightSeatConfiguration.premiumRows(listing).contains(row);
    }

    private static String requiredAttribute(
            Map<String, Object> attributes,
            String key) {
        String value = text(attributes.get(key)).trim();
        if (value.isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Flight listing is missing " + key);
        }
        return value;
    }

    private static Object[] buildSeatConfirmationArgs(
            String reference,
            long tripId,
            long flightId,
            long userId,
            List<String> seats) {
        List<Object> args = new ArrayList<>();
        args.add(reference);
        args.add(tripId);
        args.add(flightId);
        args.add(userId);
        args.addAll(seats);
        return args.toArray();
    }

    @GetMapping("/trips/availability")
    public Map<String, Object> flightAvailability(
            @RequestParam("departure_date") String departureValue,
            @RequestParam("arrival_date") String arrivalValue,
            @RequestParam(value = "return_date", required = false) String returnValue,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        OffsetDateTime departure = dateTime(departureValue);
        OffsetDateTime arrival = dateTime(arrivalValue);
        OffsetDateTime returnDate = nullableFlightDateTime(returnValue);
        if (!arrival.isAfter(departure)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "arrival_date must be after departure_date");
        }
        if (returnDate != null && returnDate.isBefore(departure)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "return_date must not be before departure_date");
        }
        return Map.of("available",
                !hasFlightScheduleConflict(userId, departure, arrival, returnDate));
    }

    private boolean hasFlightScheduleConflict(
            long userId,
            OffsetDateTime departure,
            OffsetDateTime arrival,
            OffsetDateTime returnDate) {
        LocalDate requestedStart = departure.toLocalDate();
        LocalDate requestedEnd = tripLastOccupiedDate(departure, arrival, returnDate);
        List<Map<String, Object>> trips = jdbc.queryForList("""
                SELECT departure_date, return_date, status,
                       details ->> 'arrival_date' AS arrival_date
                FROM trips
                WHERE user_id = ? AND LOWER(status) NOT IN ('cancelled', 'completed')
                """, userId);

        for (Map<String, Object> trip : trips) {
            OffsetDateTime existingDeparture = storedFlightDateTime(trip.get("departure_date"));
            if (existingDeparture == null) continue;
            OffsetDateTime existingArrival = storedFlightDateTime(trip.get("arrival_date"));
            OffsetDateTime existingReturn = storedFlightDateTime(trip.get("return_date"));
            LocalDate existingStart = existingDeparture.toLocalDate();
            LocalDate existingEnd = tripLastOccupiedDate(
                    existingDeparture, existingArrival, existingReturn);
            if (!existingStart.isAfter(requestedEnd)
                    && !requestedStart.isAfter(existingEnd)) {
                return true;
            }
        }
        return false;
    }

    private static LocalDate tripLastOccupiedDate(
            OffsetDateTime departure, OffsetDateTime arrival, OffsetDateTime returnDate) {
        LocalDate end = departure.toLocalDate();
        if (arrival != null && arrival.toLocalDate().isAfter(end)) {
            end = arrival.toLocalDate();
        }
        if (returnDate != null && returnDate.toLocalDate().isAfter(end)) {
            end = returnDate.toLocalDate();
        }
        return end;
    }

    private static OffsetDateTime nullableFlightDateTime(Object value) {
        return value == null || text(value).isBlank() ? null : dateTime(text(value));
    }

    private static OffsetDateTime storedFlightDateTime(Object value) {
        if (value instanceof OffsetDateTime dateTime) {
            return dateTime.withOffsetSameInstant(ZoneOffset.UTC);
        }
        if (value instanceof Timestamp timestamp) {
            return timestamp.toInstant().atOffset(ZoneOffset.UTC);
        }
        if (value instanceof LocalDateTime dateTime) {
            return dateTime.atOffset(ZoneOffset.UTC);
        }
        if (value instanceof java.sql.Date date) {
            return date.toLocalDate().atStartOfDay().atOffset(ZoneOffset.UTC);
        }
        if (value == null || text(value).isBlank()) return null;
        try {
            return dateTime(text(value));
        } catch (ResponseStatusException exception) {
            return null;
        }
    }

    private Map<String, Object> tripRow(long id) {
        return normalizeTripHistoryRow(jdbc.queryForMap("""
                SELECT trips.*,
                       details ->> 'arrival_date' AS arrival_date,
                       details ->> 'passenger_count' AS passenger_count,
                       ARRAY(SELECT jsonb_array_elements_text(COALESCE(
                           details -> 'selected_seats', details -> 'seat_numbers',
                           '[]'::jsonb))) AS selected_seats,
                       ARRAY(SELECT jsonb_array_elements_text(COALESCE(
                           details -> 'extras', '[]'::jsonb))) AS extras,
                       details ->> 'source' AS source,
                       details ->> 'price_currency' AS price_currency,
                       details ->> 'booking_currency' AS booking_currency,
                       details ->> 'booking_display_amount' AS booking_display_amount,
                       details ->> 'is_simulated' AS is_simulated,
                       details ->> 'refund_status' AS refund_status,
                       details ->> 'refund_method' AS refund_method
                FROM trips WHERE id = ?
                """, id));
    }

    private static Map<String, Object> normalizeTripHistoryRow(
            Map<String, Object> source) {
        Map<String, Object> row = new LinkedHashMap<>(source);
        row.put("selected_seats", postgresTextArray(row.get("selected_seats")));
        row.put("extras", postgresTextArray(row.get("extras")));
        return row;
    }

    private static List<String> postgresTextArray(Object value) {
        try {
            if (value instanceof java.sql.Array postgresArray) {
                value = postgresArray.getArray();
            }
        } catch (java.sql.SQLException exception) {
            throw new IllegalStateException("Could not read trip history array", exception);
        }
        if (value instanceof Object[] values) {
            return java.util.Arrays.stream(values)
                    .filter(java.util.Objects::nonNull)
                    .map(Object::toString)
                    .toList();
        }
        if (value instanceof List<?> values) {
            return values.stream()
                    .filter(java.util.Objects::nonNull)
                    .map(Object::toString)
                    .toList();
        }
        return List.of();
    }

    @DeleteMapping("/trips/{id}")
    @Transactional
    public ResponseEntity<?> deleteTrip(@PathVariable long id, HttpServletRequest request) {
        return ResponseEntity.ok(cancelTrip(id, requireUserId(request)));
    }

    private Map<String, Object> cancelTrip(long id, long userId) {
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT id, status, partner_listing_id,
                       details ->> 'passenger_count' AS passenger_count,
                       details ->> 'refund_status' AS refund_status,
                       details ->> 'refund_method' AS refund_method
                FROM trips WHERE id = ? AND user_id = ? FOR UPDATE
                """, id, userId);
        if (rows.isEmpty()) throw new ResponseStatusException(HttpStatus.NOT_FOUND);

        Map<String, Object> trip = rows.getFirst();
        String status = value(trip.get("status"), "upcoming");
        if ("completed".equalsIgnoreCase(status)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Completed trips cannot be cancelled");
        }
        boolean alreadyCancelled = "cancelled".equalsIgnoreCase(status);
        if (!alreadyCancelled) {
            int updated = jdbc.update("""
                    UPDATE trips
                    SET status = 'cancelled',
                        details = COALESCE(details, '{}'::jsonb) || jsonb_build_object(
                            'refund_status', 'pending_airline_review',
                            'refund_method', 'original_payment_method',
                            'refund_requested_at', NOW()),
                        updated_at = NOW()
                    WHERE id = ? AND user_id = ?
                    """, id, userId);
            if (updated == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND);
            restoreFlightSeats(
                    trip.get("partner_listing_id"),
                    integer(trip.get("passenger_count"), 1));
            jdbc.update(
                    "DELETE FROM flight_seat_holds WHERE trip_id = ? AND status = 'confirmed'",
                    id);
            // An offer package is a trip plus a booking for the stay.
            jdbc.update("""
                    UPDATE bookings SET status = 'cancelled', updated_at = NOW()
                    WHERE trip_id = ? AND user_id = ? AND type = 'package'
                      AND LOWER(status) NOT IN ('cancelled', 'completed')
                    """, id, userId);
        }

        return Map.of(
                "status", "cancelled",
            "refund_status", alreadyCancelled
                ? value(trip.get("refund_status"), "pending_airline_review")
                : "pending_airline_review",
            "refund_method", alreadyCancelled
                ? value(trip.get("refund_method"), "original_payment_method")
                : "original_payment_method");
    }

    @GetMapping("/bookings")
    public Map<String, Object> bookings(HttpServletRequest request) {
        long userId = requireUserId(request);
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT bookings.*,
                       COALESCE(bookings.price, bookings.total_amount) AS effective_price,
                       details ->> 'end_date' AS end_date,
                       details ->> 'image_url' AS image_url,
                       details ->> 'booking_currency' AS booking_currency,
                       details ->> 'booking_display_amount' AS booking_display_amount,
                       COALESCE(details ->> 'rooms',
                                details ->> 'hotel_rooms_reserved',
                                '1') AS rooms
                FROM bookings
                WHERE user_id = ?
                ORDER BY created_at DESC, id DESC
                """, userId);
        List<Map<String, Object>> payload = rows.stream().map(this::bookingPayload).toList();
        return Map.of("bookings", payload);
    }

    @GetMapping("/bookings/availability")
    public Map<String, Object> bookingAvailability(
            @RequestParam String type,
            @RequestParam String title,
            @RequestParam("start_date") String startValue,
            @RequestParam("end_date") String endValue,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String normalizedType = supportedBookingType(type);
        OffsetDateTime start = dateTime(startValue);
        OffsetDateTime end = dateTime(endValue);
        if (!end.isAfter(start)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "end_date must be after start_date");
        }
        return Map.of("available", !hasBookingScheduleConflict(
                userId, normalizedType, title, start, end));
    }

    @PostMapping("/bookings")
    @Transactional(rollbackFor = Exception.class)
    public ResponseEntity<?> createBooking(@RequestBody Map<String, Object> body, HttpServletRequest request) {
        return booking(requireUserId(request), body, false);
    }

    /**
     * Books a hotel or car that is part of a Scoutly AI travel package, with
     * the same pricing and inventory rules as {@code POST /bookings}.
     */
    public ResponseEntity<?> bookingForPackage(long userId, Map<String, Object> body) {
        return booking(userId, body, true);
    }

    private ResponseEntity<?> booking(
            long userId, Map<String, Object> body, boolean partOfPackage) {
        Long paymentAttemptId = partOfPackage
                ? null : lockSuccessfulPaymentAttempt(body, userId);
        String type = supportedBookingType(required(body, "type"));
        try {
            String title = required(body, "title");
            String subtitle = required(body, "subtitle");
            OffsetDateTime start = dateTime(required(body, "date"));
            OffsetDateTime end = nullableFlightDateTime(body.get("end_date"));
            if (end == null) end = start.plusDays(1);
            if (!end.isAfter(start)) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "end_date must be after start_date");
            }
            BigDecimal price = nonNegativePrice(body.get("price"));
            PartnerListingAttribution attribution =
                    partnerListingAttribution(body.get("partner_listing_id"), type);
            if (attribution.listingId() == null && type.equals("attraction")) {
                // A curated monument's entry fee is set by the server, never
                // by the client, so a zero price cannot skip its payment.
                BigDecimal fee = curatedMonumentFee(title);
                if (fee != null) price = fee;
            }
            requireExistingRecord("users", "id", userId, "User");
            if (attribution.partnerId() != null) {
                requireExistingRecord("partners", "id", attribution.partnerId(), "Partner");
            }
            if (attribution.listingId() != null) {
                requireExistingRecord("partner_listings", "id", attribution.listingId(), "Partner listing");
            }
            int hotelRoomCount = type.equals("hotel")
                    ? integer(body.get("rooms"), 1) : 0;
            if (type.equals("hotel")
                    && (hotelRoomCount < 1 || hotelRoomCount > MAX_HOTEL_ROOMS)) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY,
                        "rooms must be between 1 and " + MAX_HOTEL_ROOMS);
            }
            // Every reserved room is charged, not only the first one.
            price = partnerBookingPrice(
                    attribution, type, start, end, price, Math.max(1, hotelRoomCount));
            PaidDisplay paidDisplay = paidDisplay(body);
            jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR UPDATE", userId);
            if (hasBookingScheduleConflict(userId, type, title, start, end)) {
                return ResponseEntity.status(HttpStatus.CONFLICT)
                        .body(Map.of("message", "BOOKING_SCHEDULE_CONFLICT"));
            }
            boolean hotelRoomReserved = type.equals("hotel")
                    && attribution.listingId() != null;
            if (hotelRoomReserved) {
                reserveHotelRooms(attribution.listingId(), hotelRoomCount);
            }
            boolean carReserved = type.equals("car") && attribution.listingId() != null;
            if (carReserved) {
                reserveCar(attribution.listingId());
            }
            long id = insert("""
                    INSERT INTO bookings (user_id, partner_id, partner_listing_id, type, status, total_amount, title, subtitle, "date", price, ref_code, details, created_at, updated_at)
                    VALUES (?, ?, ?, ?, 'upcoming', ?, ?, ?, ?, ?, ?, CAST(? AS JSONB), NOW(), NOW())
                    """, userId, attribution.partnerId(), attribution.listingId(),
                    type, price, title, subtitle,
                    start, price, body.get("ref_code"),
                    bookingDetailsJson(end, body.get("image_url"), hotelRoomCount,
                            hotelRoomReserved, carReserved, paidDisplay));
            requirePaymentCovers(paymentAttemptId, price, !partOfPackage);
            if (paymentAttemptId != null) {
                linkPaymentAttemptToBooking(paymentAttemptId, userId, id);
            }
            String bookingReference = text(body.get("ref_code")).trim();
            if (bookingReference.length() > 120) {
                bookingReference = bookingReference.substring(0, 120);
            }
            String safeTitle = title.trim();
            if (safeTitle.length() > 120) {
                safeTitle = safeTitle.substring(0, 120);
            }
            String englishType = bookingTypeLabel(type, false);
            String arabicType = bookingTypeLabel(type, true);
            String englishReference = bookingReference.isBlank()
                    ? "" : " Reference: " + bookingReference + ".";
            String arabicReference = bookingReference.isBlank()
                    ? "" : " رقم الحجز: " + bookingReference + ".";
            if (!partOfPackage) insertUserNotification(
                    userId,
                    "booking:" + id,
                    "booking",
                    "Booking confirmed",
                    "تم تأكيد الحجز",
                    "Your " + englishType + " booking for " + safeTitle
                            + " is confirmed." + englishReference,
                    "تم تأكيد حجز " + arabicType + " " + safeTitle + "."
                            + arabicReference,
                    "booking",
                    id,
                    bookingReference.isBlank() ? null : bookingReference);
            return ResponseEntity.status(HttpStatus.CREATED)
                    .body(Map.of("booking", bookingPayload(jdbc.queryForMap("""
                            SELECT bookings.*,
                                   COALESCE(bookings.price, bookings.total_amount) AS effective_price,
                                   details ->> 'end_date' AS end_date,
                                   details ->> 'image_url' AS image_url,
                                   details ->> 'booking_currency' AS booking_currency,
                                   details ->> 'booking_display_amount' AS booking_display_amount,
                                   COALESCE(details ->> 'rooms',
                                            details ->> 'hotel_rooms_reserved',
                                            '1') AS rooms
                            FROM bookings WHERE id = ?
                            """, id))));
        } catch (ResponseStatusException exception) {
            throw exception;
        } catch (Exception exception) {
            LOG.error("Booking creation failed for user {} and type {}", userId, type, exception);
            throw new ResponseStatusException(
                    HttpStatus.INTERNAL_SERVER_ERROR, "Unable to create booking", exception);
        }
    }

    @DeleteMapping("/bookings/{id}")
    @Transactional
    public ResponseEntity<?> cancelBooking(
            @PathVariable long id, HttpServletRequest request) {
        cancelBooking(id, requireUserId(request));
        return ResponseEntity.ok(Map.of("status", "cancelled"));
    }

    private void cancelBooking(long id, long userId) {
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT status, type, partner_listing_id,
                       COALESCE((details ->> 'hotel_rooms_reserved')::integer, 0) AS hotel_rooms_reserved,
                       COALESCE((details ->> 'car_vehicle_reserved')::integer, 0) AS car_vehicle_reserved
                FROM bookings
                WHERE id = ? AND user_id = ?
                FOR UPDATE
                """, id, userId);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Booking not found");
        }

        String status = text(rows.getFirst().get("status")).toLowerCase();
        if ("completed".equals(status)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Completed bookings cannot be cancelled");
        }
        if (!"cancelled".equals(status)) {
            jdbc.update("""
                    UPDATE bookings SET status = 'cancelled', updated_at = NOW()
                    WHERE id = ? AND user_id = ?
                    """, id, userId);
            Map<String, Object> booking = rows.getFirst();
            if ("hotel".equalsIgnoreCase(text(booking.get("type")))
                    && booking.get("partner_listing_id") != null) {
                restoreHotelRooms(
                        booking.get("partner_listing_id"),
                        integer(booking.get("hotel_rooms_reserved"), 0));
            }
            if ("car".equalsIgnoreCase(text(booking.get("type")))
                    && booking.get("partner_listing_id") != null
                    && integer(booking.get("car_vehicle_reserved"), 0) > 0) {
                restoreCar(booking.get("partner_listing_id"));
            }
            if ("package".equalsIgnoreCase(text(booking.get("type")))) {
                cancelPackageItems(id, userId);
            }
        }
    }

    /** Cancels the flights, stay, car and visa request booked with a package. */
    private void cancelPackageItems(long packageBookingId, long userId) {
        List<Map<String, Object>> items = jdbc.queryForList("""
                SELECT t.id AS trip_id, b.id AS booking_id
                FROM bookings p
                CROSS JOIN LATERAL jsonb_array_elements(
                    CASE WHEN jsonb_typeof(p.details -> 'items') = 'array'
                         THEN p.details -> 'items' ELSE '[]'::jsonb END) item
                LEFT JOIN trips t
                    ON t.id::text = item ->> 'trip_id' AND t.user_id = p.user_id
                       AND LOWER(t.status) <> 'completed'
                LEFT JOIN bookings b
                    ON b.id::text = item ->> 'booking_id' AND b.user_id = p.user_id
                       AND LOWER(b.status) <> 'completed' AND b.id <> p.id
                WHERE p.id = ? AND p.user_id = ?
                UNION ALL
                SELECT t.id, NULL
                FROM bookings p
                JOIN trips t ON t.id = p.trip_id AND t.user_id = p.user_id
                WHERE p.id = ? AND p.user_id = ? AND LOWER(t.status) <> 'completed'
                """, packageBookingId, userId, packageBookingId, userId);
        for (Map<String, Object> item : items) {
            if (item.get("trip_id") != null) cancelTrip(number(item.get("trip_id")), userId);
            if (item.get("booking_id") != null) {
                cancelBooking(number(item.get("booking_id")), userId);
            }
        }
    }

    /** JSON in bookings.details: dates, hotel room count, and an optional HTTP(S) cover image. */
    static String bookingDetailsJson(
            OffsetDateTime end,
            Object imageUrl,
            int hotelRoomCount,
            boolean hotelRoomReserved) {
        return bookingDetailsJson(end, imageUrl, hotelRoomCount, hotelRoomReserved, false);
    }

    static String bookingDetailsJson(
            OffsetDateTime end,
            Object imageUrl,
            int hotelRoomCount,
            boolean hotelRoomReserved,
            boolean carReserved) {
        return bookingDetailsJson(
                end, imageUrl, hotelRoomCount, hotelRoomReserved, carReserved, null);
    }

    /** What the customer was charged, in the currency they paid in. */
    record PaidDisplay(String currency, BigDecimal amount) {}

    /**
     * Optional booking_currency + booking_display_amount sent by the app:
     * the amount actually charged in the user's currency (e.g. LYD), kept so
     * My Trips shows the booking in the currency it was paid in.
     */
    static PaidDisplay paidDisplay(Map<String, Object> body) {
        Object rawCurrency = body.get("booking_currency");
        Object rawAmount = body.get("booking_display_amount");
        if (rawCurrency == null && rawAmount == null) return null;
        String currency = rawCurrency == null
                ? "" : rawCurrency.toString().trim().toUpperCase(Locale.ROOT);
        if (!currency.matches("^[A-Z]{3}$")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "booking_currency must be an ISO currency code");
        }
        BigDecimal amount;
        try {
            amount = new BigDecimal(rawAmount == null ? "" : rawAmount.toString().trim());
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "booking_display_amount must be a number");
        }
        if (amount.signum() <= 0 || amount.compareTo(new BigDecimal("1000000000")) > 0) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "booking_display_amount is out of range");
        }
        return new PaidDisplay(currency, amount.setScale(3, RoundingMode.HALF_UP).stripTrailingZeros());
    }

    static String bookingDetailsJson(
            OffsetDateTime end,
            Object imageUrl,
            int hotelRoomCount,
            boolean hotelRoomReserved,
            boolean carReserved,
            PaidDisplay paidDisplay) {
        Map<String, Object> details = new LinkedHashMap<>();
        details.put("end_date", end.toString());
        if (paidDisplay != null) {
            details.put("booking_currency", paidDisplay.currency());
            details.put("booking_display_amount", paidDisplay.amount());
        }
        if (hotelRoomCount > 0) details.put("rooms", hotelRoomCount);
        if (hotelRoomReserved) details.put("hotel_rooms_reserved", hotelRoomCount);
        if (carReserved) details.put("car_vehicle_reserved", 1);
        if (imageUrl instanceof String url) {
            String trimmed = url.trim();
            boolean safe = trimmed.length() <= 2048
                    && (trimmed.startsWith("https://") || trimmed.startsWith("http://"));
            if (safe) details.put("image_url", trimmed);
        }
        try {
            return JSON.writeValueAsString(details);
        } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
            throw new IllegalStateException("Could not serialize booking details", exception);
        }
    }

    private void requireExistingRecord(String table, String idColumn, long recordId, String label) {
        Integer count = jdbc.queryForObject(
                "SELECT COUNT(*) FROM " + table + " WHERE " + idColumn + " = ?",
                Integer.class,
                recordId);
        if (count == null || count == 0) {
            throw new ResponseStatusException(
                    HttpStatus.BAD_REQUEST,
                    label + " not found");
        }
    }

    private String supportedBookingType(String type) {
        String normalized = type.toLowerCase();
        if (!List.of("hotel", "car", "attraction", "package").contains(normalized)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "Booking type must be hotel, car, attraction, or package");
        }
        return normalized;
    }

    private static String bookingTypeLabel(String type, boolean arabic) {
        if (arabic) {
            return switch (type) {
                case "hotel" -> "الفندق";
                case "car" -> "السيارة";
                case "attraction" -> "المعلم السياحي";
                case "package" -> "الباقة السياحية";
                default -> "الحجز";
            };
        }
        return switch (type) {
            case "hotel" -> "hotel";
            case "car" -> "car";
            case "attraction" -> "attraction";
            case "package" -> "travel package";
            default -> "booking";
        };
    }

    private void insertUserNotification(
            long userId,
            String eventKey,
            String kind,
            String titleEn,
            String titleAr,
            String bodyEn,
            String bodyAr,
            String targetType,
            long targetId,
            String bookingReference) {
        if (!userNotificationsTableAvailable()) {
            LOG.warn("Notification migration is not installed; booking was saved without inbox entry");
            return;
        }
        jdbc.update("""
                INSERT INTO public.user_notifications
                    (user_id, event_key, kind, title_en, title_ar,
                     body_en, body_ar, target_type, target_id,
                     booking_ref, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW())
                ON CONFLICT (user_id, event_key) DO NOTHING
                """,
                userId, eventKey, kind, titleEn, titleAr, bodyEn, bodyAr,
                targetType, targetId,
                bookingReference == null || bookingReference.isBlank()
                        ? null : bookingReference);
    }

    private boolean userNotificationsTableAvailable() {
        try {
            return Boolean.TRUE.equals(jdbc.queryForObject(
                    "SELECT to_regclass('public.user_notifications') IS NOT NULL",
                    Boolean.class));
        } catch (org.springframework.dao.DataAccessException exception) {
            LOG.warn("Could not check notification migration status", exception);
            return false;
        }
    }

    private boolean hasBookingScheduleConflict(
            long userId, String type, String title, OffsetDateTime start, OffsetDateTime end) {
        List<Map<String, Object>> existingBookings = jdbc.queryForList("""
                SELECT title, "date",
                       details ->> 'end_date' AS end_date
                FROM bookings
                WHERE user_id = ? AND LOWER(type) = ?
                  AND LOWER(status) NOT IN ('cancelled', 'completed')
                """, userId, type);

        for (Map<String, Object> existing : existingBookings) {
            if ("attraction".equals(type)
                    && !text(existing.get("title")).equalsIgnoreCase(title)) {
                continue;
            }
            OffsetDateTime existingStart = storedFlightDateTime(existing.get("date"));
            if (existingStart == null) continue;
            OffsetDateTime existingEnd = storedFlightDateTime(existing.get("end_date"));
            if (existingEnd == null) existingEnd = existingStart.plusDays(1);
            if (existingStart.isBefore(end) && start.isBefore(existingEnd)) return true;
        }
        return false;
    }

    @GetMapping("/transfers")
    public Map<String, Object> transfers(HttpServletRequest request) {
        long userId = requireUserId(request);
        return Map.of("transfers", jdbc.queryForList("""
                SELECT transfers.*,
                       COALESCE(transfer_schedules.duration_minutes, 60) AS duration_minutes
                FROM transfers
                LEFT JOIN transfer_schedules ON transfer_schedules.transfer_id = transfers.id
                WHERE transfers.user_id = ?
                ORDER BY transfers.created_at DESC
                """, userId));
    }

    /** Off = taxis are "coming soon": no new bookings, existing rides stay. */
    private boolean taxiEnabled;

    @Value("${scoutly.taxi.enabled:false}")
    public void setTaxiEnabled(boolean enabled) {
        this.taxiEnabled = enabled;
    }

    private void requireTaxiEnabled() {
        if (!taxiEnabled) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "TAXI_COMING_SOON");
        }
    }

    /** The app asks this before payment, so a closed service never charges. */
    @GetMapping("/transfers/availability")
    public Map<String, Object> transferAvailability(
            @RequestParam("pickup_time") String pickupValue,
            @RequestParam("duration_minutes") int durationMinutes,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        requireTaxiEnabled();
        validateTransferDuration(durationMinutes);
        OffsetDateTime pickupTime = dateTime(pickupValue);
        return Map.of("available",
                !hasTransferScheduleConflict(userId, pickupTime, durationMinutes));
    }

    @PostMapping("/transfers")
    @Transactional(rollbackFor = Exception.class)
    public ResponseEntity<?> createTransfer(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        long userId = requireUserId(request);
        try {
            Long paymentAttemptId = lockSuccessfulPaymentAttempt(body, userId);
            // A ride already paid for when the service closed is still honoured.
            if (paymentAttemptId == null) requireTaxiEnabled();
            OffsetDateTime pickupTime = dateTime(required(body, "pickup_time"));
            int durationMinutes = integer(body.get("duration_minutes"), 0);
            validateTransferDuration(durationMinutes);
            PartnerListingAttribution attribution =
                    partnerListingAttribution(body.get("partner_listing_id"), "transfer");
            requireExistingRecord("users", "id", userId, "User");
            if (attribution.partnerId() != null) {
                requireExistingRecord("partners", "id", attribution.partnerId(), "Partner");
            }
            if (attribution.listingId() != null) {
                requireExistingRecord("partner_listings", "id", attribution.listingId(), "Partner listing");
            }
            TransferTerms terms = transferTerms(attribution.listingId(), body);
            BigDecimal price = partnerBookingPrice(
                    attribution,
                    "transfer",
                    pickupTime,
                    pickupTime.plusMinutes(durationMinutes),
                    decimal(body.get("price")));
            jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR UPDATE", userId);
            if (hasTransferScheduleConflict(userId, pickupTime, durationMinutes)) {
                return ResponseEntity.status(HttpStatus.CONFLICT)
                        .body(Map.of("message", "TAXI_SCHEDULE_CONFLICT"));
            }
            long id = insert("""
                    INSERT INTO transfers (user_id, partner_id, partner_listing_id, provider_name, vehicle_type, pickup_location, dropoff_location,
                    pickup_time, price, passengers, status, created_at, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NOW(), NOW())
                    """, userId, attribution.partnerId(), attribution.listingId(),
                    terms.providerName(), terms.vehicleType(),
                    terms.pickupLocation(), terms.dropoffLocation(),
                    pickupTime, price,
                    terms.passengers(), "confirmed");
            jdbc.update(
                    "INSERT INTO transfer_schedules (transfer_id, duration_minutes) VALUES (?, ?)",
                    id, durationMinutes);
            saveTransferRoute(id, body);
            requirePaymentCovers(paymentAttemptId, price, true);
            if (paymentAttemptId != null) {
                linkPaymentAttemptToTransfer(paymentAttemptId, userId, id);
            }
            Map<String, Object> transfer = jdbc.queryForMap("SELECT * FROM transfers WHERE id = ?", id);
            transfer.put("id", Long.toString(id));
            transfer.put("duration_minutes", durationMinutes);
            return ResponseEntity.status(HttpStatus.CREATED).body(Map.of("transfer", transfer));
        } catch (ResponseStatusException exception) {
            throw exception;
        } catch (Exception exception) {
            LOG.error("Transfer creation failed for user {}", userId, exception);
            throw new ResponseStatusException(
                    HttpStatus.INTERNAL_SERVER_ERROR, "Unable to create transfer", exception);
        }
    }

    private volatile boolean transferRouteColumnsFound;

    /**
     * Keeps the pickup and drop-off points the customer chose on the map, so
     * the ride screen can draw the route. Optional: skipped when the points
     * are missing or outside Libya, or migration 20261222 is not installed.
     */
    private void saveTransferRoute(long transferId, Map<String, Object> body) {
        Double pickupLat = optionalCoordinate(body.get("pickup_lat"));
        Double pickupLng = optionalCoordinate(body.get("pickup_lng"));
        Double dropoffLat = optionalCoordinate(body.get("dropoff_lat"));
        Double dropoffLng = optionalCoordinate(body.get("dropoff_lng"));
        if (!LibyaScope.contains(pickupLat, pickupLng)
                || !LibyaScope.contains(dropoffLat, dropoffLng)) {
            return;
        }
        if (!transferRouteColumnsFound) {
            Integer columns = jdbc.queryForObject("""
                    SELECT COUNT(*) FROM information_schema.columns
                    WHERE table_schema = 'public' AND table_name = 'transfers'
                      AND column_name IN ('pickup_lat', 'pickup_lng', 'dropoff_lat', 'dropoff_lng')
                    """, Integer.class);
            transferRouteColumnsFound = columns != null && columns == 4;
            if (!transferRouteColumnsFound) return;
        }
        jdbc.update("""
                UPDATE transfers
                SET pickup_lat = ?, pickup_lng = ?, dropoff_lat = ?, dropoff_lng = ?
                WHERE id = ?
                """, pickupLat, pickupLng, dropoffLat, dropoffLng, transferId);
    }

    private static Double optionalCoordinate(Object value) {
        if (value == null) return null;
        try {
            double parsed = Double.parseDouble(value.toString());
            return Double.isFinite(parsed) ? parsed : null;
        } catch (NumberFormatException exception) {
            return null;
        }
    }

    /** Largest party a transfer can carry when no partner listing says otherwise. */
    static final int MAX_TRANSFER_PASSENGERS = 20;
    private static final int TRANSFER_TEXT_LIMIT = 255;

    private record TransferTerms(
            String providerName, String vehicleType,
            String pickupLocation, String dropoffLocation, int passengers) {}

    /**
     * What a transfer booking stores. For a partner listing the provider,
     * vehicle and route cities come from the listing, so a customer cannot
     * buy a cheap listing and book a different route or a bigger party.
     * The customer's own pickup and drop-off addresses are kept next to the
     * listing's city as detail for the driver.
     */
    private TransferTerms transferTerms(Long listingId, Map<String, Object> body) {
        String provider = boundedText(required(body, "provider_name"), "provider_name");
        String vehicle = boundedText(required(body, "vehicle_type"), "vehicle_type");
        String pickup = boundedText(required(body, "pickup_location"), "pickup_location");
        String dropoff = boundedText(required(body, "dropoff_location"), "dropoff_location");
        int passengers = integer(body.get("passengers"), 1);
        int maxPassengers = MAX_TRANSFER_PASSENGERS;

        if (listingId != null) {
            List<Map<String, Object>> rows = jdbc.queryForList("""
                    SELECT p.name AS partner_name,
                           l.attributes ->> 'vehicle_type' AS vehicle_type,
                           l.attributes ->> 'pickup_location' AS pickup_location,
                           l.attributes ->> 'dropoff_location' AS dropoff_location,
                           l.attributes ->> 'max_passengers' AS max_passengers
                    FROM partner_listings l
                    JOIN partners p ON p.id = l.partner_id
                    WHERE l.id = ?
                    """, listingId);
            if (rows.isEmpty()) {
                throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Partner listing not found");
            }
            Map<String, Object> listing = rows.getFirst();
            provider = value(listing.get("partner_name"), provider);
            String listingVehicle = text(listing.get("vehicle_type")).trim();
            vehicle = listingVehicle.isEmpty() ? "sedan" : listingVehicle;
            pickup = routePoint(text(listing.get("pickup_location")), pickup);
            dropoff = routePoint(text(listing.get("dropoff_location")), dropoff);
            maxPassengers = positiveInteger(listing.get("max_passengers"), 4);
        }
        if (passengers < 1 || passengers > maxPassengers) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "TRANSFER_TOO_MANY_PASSENGERS");
        }
        return new TransferTerms(provider, vehicle, pickup, dropoff, passengers);
    }

    /** The listing's city, followed by the customer's address when it adds detail. */
    static String routePoint(String listingCity, String customerText) {
        String city = listingCity == null ? "" : listingCity.trim();
        String detail = customerText == null ? "" : customerText.trim();
        if (city.isEmpty()) return detail;
        if (detail.isEmpty() || detail.equalsIgnoreCase(city)) return city;
        String combined = city + " — " + detail;
        return combined.length() <= TRANSFER_TEXT_LIMIT
                ? combined
                : combined.substring(0, TRANSFER_TEXT_LIMIT);
    }

    private static String boundedText(String value, String field) {
        String trimmed = value.trim();
        if (trimmed.length() > TRANSFER_TEXT_LIMIT) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, field + " is too long");
        }
        return trimmed;
    }

    private static int positiveInteger(Object value, int fallback) {
        try {
            int parsed = Integer.parseInt(text(value).trim());
            return parsed > 0 ? parsed : fallback;
        } catch (NumberFormatException exception) {
            return fallback;
        }
    }

    private boolean hasTransferScheduleConflict(
            long userId, OffsetDateTime pickupTime, int durationMinutes) {
        OffsetDateTime requestedEnd = pickupTime.plusMinutes(durationMinutes);
        List<Map<String, Object>> transfers = jdbc.queryForList("""
                SELECT transfers.pickup_time, transfers.status,
                       COALESCE(transfer_schedules.duration_minutes, 60) AS duration_minutes
                FROM transfers
                LEFT JOIN transfer_schedules ON transfer_schedules.transfer_id = transfers.id
                WHERE transfers.user_id = ?
                  AND LOWER(transfers.status) NOT IN ('cancelled', 'completed')
                """, userId);

        for (Map<String, Object> transfer : transfers) {
                OffsetDateTime existingStart =
                    storedFlightDateTime(transfer.get("pickup_time"));
            if (existingStart == null) continue;
            int existingDuration = integer(transfer.get("duration_minutes"), 60);
            if (existingDuration < 1) existingDuration = 60;
            OffsetDateTime existingEnd = existingStart.plusMinutes(existingDuration);
            if (existingStart.isBefore(requestedEnd)
                    && pickupTime.isBefore(existingEnd)) {
                return true;
            }
        }
        return false;
    }

    private static void validateTransferDuration(int durationMinutes) {
        if (durationMinutes < 1 || durationMinutes > 1440) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "duration_minutes must be between 1 and 1440");
        }
    }

    @PostMapping("/payments/checkout")
    public ResponseEntity<?> checkout(
            @RequestBody Map<String, Object> body, HttpServletRequest request) {
        long userId = requireUserId(request);
        BigDecimal amount = decimal(required(body, "amount"));
        if (amount.signum() < 0) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "amount must not be negative");
        }
        String currency = value(body, "currency", "USD").toUpperCase(Locale.ROOT);
        if (!currency.matches("[A-Z]{3}")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "currency must be a 3-letter code");
        }
        String method = value(body, "payment_method", "").toLowerCase(Locale.ROOT);
        Long tripRequest = body.get("trip_request_id") instanceof Number id
                ? id.longValue() : null;
        // Refused before the customer pays, not afterwards.
        if (tripRequest != null) {
            requireCovers(amount, currency,
                    CustomerRequestController.payableTotal(jdbc, tripRequest, userId));
        }
        if (livePayments()) {
            String gateway = gatewayFor(method);
            if (gateway == null) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "payment_method is not available");
            }
            ResponseEntity<?> session = mypayCheckout(userId, amount, currency, method, body);
            if (tripRequest != null && session.getStatusCode().is2xxSuccessful()
                    && session.getBody() instanceof Map<?, ?> opened) {
                jdbc.update("UPDATE payment_attempts SET trip_request_id = ?"
                                + " WHERE session_id = ? AND user_id = ?",
                        tripRequest, opened.get("session_id"), userId);
            }
            return session;
        }
        if (!method.isEmpty() && !offeredPaymentMethods().contains(method)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "payment_method is not available");
        }
        return ResponseEntity.ok(Map.of(
                "session_id", "mock_" + UUID.randomUUID(),
                "checkout_url", "mock://checkout",
                "flow", "simulated",
                "payment_method", method.isEmpty() ? "sadad" : method));
    }

    /**
     * Any MyPay method: the server creates the payment and the app opens
     * MyPay's page, or takes the payment itself when it asked for a native
     * session and MyPay opened one. From the page MyPay sends the browser back to
     * /payments/mypay/return; the outcome always comes from MyPay's status
     * enquiry, made by this server.
     */
    private ResponseEntity<?> mypayCheckout(
            long userId, BigDecimal amount, String currency, String method,
            Map<String, Object> body) {
        BigDecimal amountLyd = toLyd(amount, currency);
        if (amountLyd.signum() <= 0) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "amount must be positive");
        }
        String gateway = MYPAY_GATEWAYS.get(method);
        String sessionId = "mp_" + UUID.randomUUID().toString().replace("-", "");
        long attemptId = insert("""
                INSERT INTO payment_attempts
                    (session_id, user_id, amount, currency, status, is_simulation,
                     provider, payment_method, gateway)
                VALUES (?, ?, ?, 'LYD', 'pending', FALSE, 'mypay', ?, ?)
                """, sessionId, userId, amountLyd, method, gateway);
        String back = publicApiUrl + "/payments/mypay/return?session_id=" + sessionId;
        String cancel = back + "&canceled=1";
        String mobile = libyanMobile(value(body, "mobile_number", ""));
        MyPayClient.Created created = Boolean.TRUE.equals(body.get("native"))
                ? mypay.createNativePayment(amountLyd, gateway, sessionId, back, cancel, mobile)
                : new MyPayClient.Created(mypay.createPayment(
                        amountLyd, gateway, sessionId, back, cancel, mobile), null);
        MyPayClient.Response answer = created.payment();
        boolean usable = answer.ok() && answer.paymentUrl() != null
                && answer.paymentUrl().startsWith("https://")
                && answer.token() != null && answer.token().length() <= 64;
        if (!usable) {
            String code = answer.httpStatus() == 0 ? "GATEWAY_UNREACHABLE"
                    : answer.ok() ? "INVALID_RESPONSE" : "MYPAY_" + answer.httpStatus();
            jdbc.update("""
                    UPDATE payment_attempts
                    SET status = 'failed', failure_code = ?, updated_at = NOW()
                    WHERE id = ? AND user_id = ?
                    """, code, attemptId, userId);
            Map<String, Object> error = new LinkedHashMap<>();
            error.put("message", answer.message() == null || answer.message().isBlank()
                    ? "PAYMENT_GATEWAY_ERROR" : answer.message());
            error.put("code", code);
            return ResponseEntity.status(answer.ok() || answer.httpStatus() == 0
                            || answer.httpStatus() >= 500
                            ? HttpStatus.BAD_GATEWAY : HttpStatus.UNPROCESSABLE_ENTITY)
                    .body(error);
        }
        jdbc.update("""
                UPDATE payment_attempts SET process_id = ?, updated_at = NOW()
                WHERE id = ? AND user_id = ?
                """, answer.token(), attemptId, userId);
        Map<String, Object> session = new LinkedHashMap<>();
        session.put("session_id", sessionId);
        session.put("payment_method", method);
        session.put("flow", "redirect");
        session.put("amount", amountLyd);
        session.put("currency", "LYD");
        session.put("checkout_url", answer.paymentUrl());
        MyPayClient.NativeSession inApp = created.inApp();
        if (inApp != null) {
            session.put("flow", "native");
            session.put("native", Map.of(
                    "session_id", inApp.id(),
                    "session_token", inApp.token(),
                    "environment", inApp.environment(),
                    "gateway", gateway));
        }
        return ResponseEntity.ok(session);
    }

    /** A payment MyPay called cancelled may still succeed a little later. */
    private static final java.time.Duration MYPAY_LATE_SUCCESS = java.time.Duration.ofHours(6);

    /**
     * Asks MyPay for a payment's status and records it: paid in full (LYD)
     * → success; cancelled, failed or expired → failed (CANCELED); otherwise
     * unchanged. A recent CANCELED attempt can still become a success.
     */
    private void mypaySettle(long attemptId, String sessionId, String token, BigDecimal expected) {
        if (mypay == null || !mypay.configured()) return;
        MyPayClient.Response answer = mypay.status(token, sessionId);
        if (answer.paid()) {
            boolean covered = answer.amount() != null && answer.amount().compareTo(expected) >= 0
                    && (answer.currency() == null || "LYD".equalsIgnoreCase(answer.currency()));
            if (!covered) {
                jdbc.update("""
                        UPDATE payment_attempts
                        SET status = 'failed', failure_code = 'AMOUNT_MISMATCH', updated_at = NOW()
                        WHERE id = ? AND status = 'pending'
                        """, attemptId);
                return;
            }
            String transactionId = answer.transactionId() != null ? answer.transactionId() : token;
            jdbc.update("""
                    UPDATE payment_attempts
                    SET status = 'success', transaction_id = ?, failure_code = NULL, updated_at = NOW()
                    WHERE id = ?
                      AND (status = 'pending'
                           OR (status = 'failed' AND failure_code = 'CANCELED' AND updated_at > ?))
                    """, transactionId == null ? null : truncate(transactionId, 64), attemptId,
                    java.sql.Timestamp.from(java.time.Instant.now().minus(MYPAY_LATE_SUCCESS)));
        } else if (answer.notPaid()) {
            jdbc.update("""
                    UPDATE payment_attempts
                    SET status = 'failed', failure_code = 'CANCELED', updated_at = NOW()
                    WHERE id = ? AND status = 'pending'
                    """, attemptId);
        }
    }

    /**
     * Where MyPay sends the customer's browser back (paid or cancelled). It
     * carries only our random session id; the result is MyPay's own status,
     * asked by this server. The browser then goes on to /payments/success or
     * /payments/cancel, which the app's checkout view watches for.
     */
    @GetMapping("/payments/mypay/return")
    public ResponseEntity<?> mypayReturn(@RequestParam(name = "session_id", defaultValue = "") String sessionId) {
        if (mypay == null || !mypay.configured() || !sessionId.matches("mp_[0-9a-f]{32}")) {
            return paymentPage(HttpStatus.NOT_FOUND, false);
        }
        setLocalRlsSetting("app.payment_session", sessionId);
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT id, status, amount, process_id FROM payment_attempts
                WHERE session_id = ? AND provider = 'mypay'
                """, sessionId);
        if (rows.isEmpty()) return paymentPage(HttpStatus.NOT_FOUND, false);
        Map<String, Object> attempt = rows.getFirst();
        long attemptId = number(attempt.get("id"));
        if ("pending".equals(text(attempt.get("status")))) {
            mypaySettle(attemptId, sessionId, text(attempt.get("process_id")),
                    new BigDecimal(text(attempt.get("amount"))));
        }
        boolean paid = "success".equals(jdbc.queryForObject(
                "SELECT status FROM payment_attempts WHERE id = ?", String.class, attemptId));
        if (publicApiUrl.isEmpty()) return paymentPage(HttpStatus.OK, paid);
        return ResponseEntity.status(HttpStatus.FOUND)
                .location(java.net.URI.create(publicApiUrl + "/payments/"
                        + (paid ? "success" : "cancel") + "?session_id=" + sessionId))
                .build();
    }

    @GetMapping("/payments/success")
    public ResponseEntity<String> paymentSucceededPage() {
        return paymentPage(HttpStatus.OK, true);
    }

    @GetMapping("/payments/cancel")
    public ResponseEntity<String> paymentCancelledPage() {
        return paymentPage(HttpStatus.OK, false);
    }

    private static ResponseEntity<String> paymentPage(HttpStatus status, boolean paid) {
        String ar = paid ? "تم الدفع بنجاح" : "لم تكتمل عملية الدفع";
        String en = paid ? "Payment received" : "Payment not completed";
        String html = """
                <!doctype html><html lang="ar" dir="rtl"><head><meta charset="utf-8">
                <meta name="viewport" content="width=device-width,initial-scale=1">
                <title>Scoutly</title></head>
                <body style="font-family:system-ui,sans-serif;text-align:center;padding:48px 16px">
                <h1>%s</h1><p>يمكنك العودة إلى تطبيق Scoutly.</p>
                <p dir="ltr">%s. You can return to the Scoutly app.</p></body></html>
                """.formatted(ar, en);
        return ResponseEntity.status(status)
                .contentType(new org.springframework.http.MediaType("text", "html", StandardCharsets.UTF_8))
                .header("Cache-Control", "no-store")
                .body(html);
    }

    /** "+218 91-234 5678", "00218912345678", "218912345678" → "0912345678". */
    static String libyanMobile(String raw) {
        String digits = raw == null ? "" : raw.replaceAll("[\\s\\-()]", "");
        if (digits.startsWith("+")) digits = digits.substring(1);
        if (digits.startsWith("00")) digits = digits.substring(2);
        if (digits.startsWith("218")) digits = "0" + digits.substring(3);
        if (digits.length() == 9 && digits.startsWith("9")) digits = "0" + digits;
        return digits;
    }

    private static String truncate(String value, int max) {
        return value.length() <= max ? value : value.substring(0, max);
    }

    /** Converts an amount to Libyan dinars with the admin-set rate (rounded up). */
    BigDecimal toLyd(BigDecimal amount, String currency) {
        if ("LYD".equals(currency)) return amount.setScale(2, RoundingMode.UP);
        BigDecimal usd = toUsd(amount, currency);
        BigDecimal perUsd = appSettings == null ? null : appSettings.lydPerUsd();
        if (usd == null || perUsd == null || perUsd.signum() <= 0) {
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE,
                    "The LYD exchange rate is not set");
        }
        return usd.multiply(perUsd).setScale(2, RoundingMode.UP);
    }

    /** Amount in US dollars, or null when no rate is known for the currency. */
    BigDecimal toUsd(BigDecimal amount, String currency) {
        String code = currency == null ? "" : currency.trim().toUpperCase(Locale.ROOT);
        if ("USD".equals(code)) return amount;
        BigDecimal perUsd = null;
        if ("LYD".equals(code)) {
            perUsd = appSettings == null ? null : appSettings.lydPerUsd();
        } else if (exchangeRates != null) {
            try {
                perUsd = exchangeRates.perUsd(code);
            } catch (RuntimeException exception) {
                LOG.warn("Exchange rates unavailable for {}: {}", code, exception.toString());
            }
        }
        if (perUsd == null || perUsd.signum() <= 0) return null;
        return amount.divide(perUsd, 6, RoundingMode.HALF_UP);
    }

    /**
     * A booking may be confirmed only with a payment that covers its price
     * (the server's price, in USD). With real payments on, a priced booking
     * outside a package needs a payment at all.
     */
    private void requirePaymentCovers(
            Long attemptId, BigDecimal priceUsd, boolean standalone) {
        BigDecimal price = priceUsd == null ? BigDecimal.ZERO : priceUsd;
        if (attemptId == null) {
            if (standalone && price.signum() > 0 && livePayments()) {
                throw new ResponseStatusException(HttpStatus.PAYMENT_REQUIRED, "PAYMENT_REQUIRED");
            }
            return;
        }
        Map<String, Object> attempt = jdbc.queryForMap(
                "SELECT amount, currency FROM payment_attempts WHERE id = ?", attemptId);
        requireCovers(new BigDecimal(text(attempt.get("amount"))),
                text(attempt.get("currency")), price);
    }

    private void requireCovers(BigDecimal amount, String currency, BigDecimal priceUsd) {
        BigDecimal paidUsd = toUsd(amount, currency);
        BigDecimal required = priceUsd.multiply(BigDecimal.ONE.subtract(PAYMENT_TOLERANCE));
        if (paidUsd == null || paidUsd.compareTo(required) < 0) {
            throw new ResponseStatusException(
                    HttpStatus.PAYMENT_REQUIRED, "PAYMENT_AMOUNT_TOO_LOW");
        }
    }

    @GetMapping("/payments/verify/{sessionId}")
    public Map<String, Object> paymentAttempt(
            @PathVariable String sessionId, HttpServletRequest request) {
        long userId = requireUserId(request);
        if (!paymentAttemptsTableAvailable()) {
            return Map.of(
                    "attempted", false,
                    "paid", false,
                    "session_id", sessionId);
        }
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT id, status, amount, process_id, provider, failure_code
                FROM payment_attempts
                WHERE session_id = ? AND user_id = ?
                """, sessionId, userId);
        if (rows.isEmpty()) {
            return Map.of(
                    "attempted", false,
                    "paid", false,
                    "session_id", sessionId);
        }
        Map<String, Object> row = rows.getFirst();
        String status = value(row.get("status"), "failed");
        // MyPay: the page may have been closed before returning; ask MyPay.
        if ("mypay".equals(text(row.get("provider")))
                && ("pending".equals(status)
                    || ("failed".equals(status) && "CANCELED".equals(text(row.get("failure_code")))))) {
            mypaySettle(number(row.get("id")), sessionId, text(row.get("process_id")),
                    new BigDecimal(text(row.get("amount"))));
            status = value(jdbc.queryForObject(
                    "SELECT status FROM payment_attempts WHERE id = ? AND user_id = ?",
                    String.class, number(row.get("id")), userId), "failed");
        }
        return Map.of(
                "attempted", true,
                "attempt_id", number(row.get("id")),
                "status", status,
                "paid", "success".equals(status),
                "pending", "pending".equals(status),
                "session_id", sessionId);
    }

    @PostMapping("/payments/verify/{sessionId}")
    @Transactional
    public ResponseEntity<?> recordPaymentAttempt(
            @PathVariable String sessionId,
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        if (livePayments()) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Simulated payments are disabled");
        }
        if (sessionId == null || !sessionId.startsWith("mock_")
                || sessionId.length() > 128) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid simulated payment session");
        }
        if (!(body.get("paid") instanceof Boolean paid)) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "paid must be a boolean");
        }
        // payment_attempts.amount is NUMERIC(12,2): normalize to that scale
        // before storing and comparing, otherwise converted amounts (binary
        // floating-point noise, or LYD's third decimal) never match the stored
        // row and every verification fails with 409.
        BigDecimal amount = decimal(required(body, "amount"))
                .setScale(2, RoundingMode.HALF_UP);
        if (amount.signum() < 0) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "amount must not be negative");
        }
        String currency = value(body, "currency", "USD").toUpperCase(Locale.ROOT);
        if (!currency.matches("[A-Z]{3}")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "currency must be a 3-letter code");
        }
        String status = paid ? "success" : "failed";
        if (!paymentAttemptsTableAvailable()) {
            // Simulator only: without the ledger migration the outcome cannot be
            // stored, but checkout must not fail. Bookings then proceed without a
            // payment_attempt_id, exactly as they did before the ledger existed.
            LOG.warn("payment_attempts table is missing; apply migration "
                    + "20261104_payment_attempts.sql to record simulated payments");
            Map<String, Object> unrecorded = new LinkedHashMap<>();
            unrecorded.put("status", status);
            unrecorded.put("paid", paid);
            unrecorded.put("is_simulation", true);
            unrecorded.put("recorded", false);
            return ResponseEntity.status(HttpStatus.CREATED).body(unrecorded);
        }
        jdbc.update("""
                INSERT INTO payment_attempts
                    (session_id, user_id, amount, currency, status, is_simulation)
                VALUES (?, ?, ?, ?, ?, TRUE)
                ON CONFLICT (session_id) DO NOTHING
                """, sessionId, userId, amount, currency, status);

        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT id, user_id, amount, currency, status
                FROM payment_attempts WHERE session_id = ?
                """, sessionId);
        if (rows.isEmpty() || number(rows.getFirst().get("user_id")) != userId) {
            throw new ResponseStatusException(HttpStatus.CONFLICT,
                    "Payment session is already associated with another account");
        }
        Map<String, Object> row = rows.getFirst();
        boolean sameRequest = status.equals(row.get("status"))
                && amount.compareTo(new BigDecimal(text(row.get("amount")))) == 0
                && currency.equals(text(row.get("currency")).trim());
        if (!sameRequest) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Payment session was already recorded differently");
        }
        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of(
                "attempt_id", number(row.get("id")),
                "status", status,
                "paid", paid,
                "is_simulation", true));
    }

    @GetMapping("/maps/search")
    public Map<String, Object> mapsSearch(@RequestParam String query,
                                          @RequestParam double lat,
                                          @RequestParam double lng,
                                          @RequestParam(defaultValue = "attraction") String category,
                                          @RequestParam(defaultValue = "ar") String language,
                                          @RequestParam(defaultValue = "10") int limit,
                                          HttpServletRequest request) {
        long userId = requireUserId(request);
        if (!LibyaScope.contains(lat, lng)) {
            return Map.of("results", List.of(), "message", LibyaScope.OUTSIDE_LIBYA_MESSAGE);
        }
        if (serpApiKey.isBlank()) throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "SERPAPI_KEY is not configured");
        // Every search is billed by SerpAPI, so each account gets a few per hour.
        if (!nearbySearchLimiter.tryAcquire("nearby:" + userId)
                || !sharedAcquire("nearby-search", Long.toString(userId), Duration.ofHours(1),
                        NEARBY_SEARCHES_PER_HOUR)) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS, "Too many map searches; try again later");
        }
        String url = UriComponentsBuilder.fromUriString("https://serpapi.com/search.json")
                .queryParam("engine", "google_maps").queryParam("q", query)
                .queryParam("ll", "@" + lat + "," + lng + ",14z")
                .queryParam("hl", "ar".equalsIgnoreCase(language) ? "ar" : "en")
                .queryParam("nearby", "true").queryParam("num", Math.min(Math.max(limit, 1), 20))
                .queryParam("api_key", serpApiKey).build().encode().toUriString();
        Map<?, ?> response = http.get().uri(url).retrieve().body(Map.class);
        List<?> source = response != null && response.get("local_results") instanceof List<?> list ? list : List.of();
        List<Map<String, Object>> results = new ArrayList<>();
        for (Object item : source) {
            if (!(item instanceof Map<?, ?> place)) continue;
            Map<?, ?> coordinates = place.get("gps_coordinates") instanceof Map<?, ?> c ? c : Map.of();
            Map<String, Object> result = new LinkedHashMap<>();
            result.put("title", value(place.get("title"), ""));
            result.put("address", value(place.get("address"), ""));
            result.put("category", category);
            result.put("place_id", place.get("place_id"));
            result.put("rating", place.get("rating"));
            result.put("reviews", place.get("reviews"));
            result.put("phone", place.get("phone"));
            result.put("website", place.get("website"));
            result.put("latitude", coordinates.get("latitude"));
            result.put("longitude", coordinates.get("longitude"));
            result.put("type", place.get("type"));
            result.put("thumbnail", place.get("thumbnail"));
            results.add(result);
        }
        return libyaOnly(Map.of("results", results), "results");
    }

    private Map<String, Object> authPayload(long userId, HttpServletRequest request) {
        setLocalRlsSetting("app.user_id", Long.toString(userId));
        Map<String, Object> identity = jdbc.queryForMap(
                "SELECT role, partner_id FROM users WHERE id = ?", userId);
        String role = text(identity.get("role")).trim().toLowerCase(Locale.ROOT);
        if (!Set.of("admin", "partner", "customer").contains(role)) {
            throw new ResponseStatusException(HttpStatus.FORBIDDEN, "Unsupported account role");
        }
        setLocalRlsSetting("app.auth_role", role);
        Object rawPartnerId = identity.get("partner_id");
        String partnerId = rawPartnerId instanceof Number number && number.longValue() > 0
                ? Long.toString(number.longValue())
                : "";
        setLocalRlsSetting("app.partner_id", partnerId);

        Map<String, Object> payload = new LinkedHashMap<>(sessionTokens.issue(
                userId, "1".equals(request.getHeader("X-Session-Refresh"))).toMap());
        payload.put("user", userPayload(userId, request));
        return payload;
    }

    private void setLocalRlsSetting(String name, String value) {
        jdbc.queryForObject("SELECT set_config(?, ?, TRUE)", String.class, name, value);
    }

    private Map<String, Object> userPayload(long userId, HttpServletRequest request) {
        Map<String, Object> user = jdbc.queryForMap("""
                SELECT u.id, u.name, u.email, u.phone, u.role,
                       to_jsonb(u) ->> 'username' AS username,
                       u.partner_id, partners.name AS partner_name,
                       partners.service_type AS partner_service_type, p.photo_url
                FROM users u
                LEFT JOIN partners ON partners.id = u.partner_id
                LEFT JOIN user_profiles p ON p.user_id = u.id
                WHERE u.id = ?
                """, userId);
        user.put("id", number(user.get("id")));
        String photoUrl = text(user.get("photo_url"));
        if (!photoUrl.isBlank()) {
            user.put("photo_url", ServletUriComponentsBuilder.fromRequestUri(request)
                    .replacePath(photoUrl)
                    .replaceQuery(null)
                    .build()
                    .toUriString());
        }
        return user;
    }

    private void saveProfilePhotoUrl(long userId, String photoUrl) {
        jdbc.update("""
                INSERT INTO user_profiles (user_id, photo_url, created_at, updated_at)
                VALUES (?, ?, NOW(), NOW())
                ON CONFLICT (user_id) DO UPDATE SET photo_url = EXCLUDED.photo_url, updated_at = NOW()
                """, userId, photoUrl);
    }

    private Map<String, Object> bookingPayload(Map<String, Object> row) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("id", Long.toString(number(row.get("id"))));
        result.put("type", row.get("type"));
        result.put("title", value(row.get("title"), ""));
        result.put("subtitle", value(row.get("subtitle"), ""));
        result.put("date", row.get("date") == null ? null : row.get("date").toString());
        result.put("end_date", row.get("end_date") == null ? null : row.get("end_date").toString());
        Object price = row.get("effective_price");
        if (price == null) price = row.get("price");
        if (price == null) price = row.get("total_amount");
        result.put("price", price);
        result.put("ref_code", row.get("ref_code"));
        result.put("image_url", row.get("image_url"));
        result.put("partner_listing_id", row.get("partner_listing_id"));
        result.put("rooms", row.get("rooms"));
        if (row.get("booking_currency") != null && row.get("booking_display_amount") != null) {
            result.put("booking_currency", row.get("booking_currency"));
            result.put("booking_display_amount", row.get("booking_display_amount"));
        }
        result.put("status", value(row.get("status"), "upcoming"));
        return result;
    }

    private PartnerListingAttribution partnerListingAttribution(
            Object rawListingId, String requestedType) {
        if (rawListingId == null || text(rawListingId).isBlank()) {
            return new PartnerListingAttribution(null, null, null, null);
        }

        long listingId;
        try {
            listingId = Long.parseLong(text(rawListingId));
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid partner listing");
        }
        List<Map<String, Object>> listings = jdbc.queryForList("""
                SELECT l.id, l.partner_id, l.type, l.active, l.price,
                       l.tax_and_fees_percentage
                FROM partner_listings l
                JOIN partners p ON p.id = l.partner_id AND p.status = 'active'
                WHERE l.id = ?
                """, listingId);
        if (listings.isEmpty()) {
            throw new ResponseStatusException(
                    HttpStatus.NOT_FOUND, "Partner listing not found");
        }
        Map<String, Object> listing = listings.getFirst();
        if (!bool(listing.get("active"), false)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Partner listing is not available");
        }
        String listingType = text(listing.get("type"));
        boolean typeMatches = switch (requestedType) {
            case "flight" -> "flight".equals(listingType);
            case "hotel", "car", "attraction", "package" ->
                    requestedType.equals(listingType);
            case "transfer" -> "transfer".equals(listingType);
            default -> false;
        };
        if (!typeMatches) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "Partner listing does not match the reservation type");
        }
        Object taxAndFees = listing.get("tax_and_fees_percentage");
        return new PartnerListingAttribution(
                number(listing.get("partner_id")),
                number(listing.get("id")),
                decimal(listing.get("price")),
                taxAndFees == null ? DEFAULT_HOTEL_TAX_AND_FEES : decimal(taxAndFees));
    }

    private BigDecimal partnerBookingPrice(
            PartnerListingAttribution attribution,
            String type,
            OffsetDateTime start,
            OffsetDateTime end,
            BigDecimal clientPrice) {
        return partnerBookingPrice(attribution, type, start, end, clientPrice, 1);
    }

    /** {@code rooms} multiplies a hotel stay; it is ignored for other types. */
    private BigDecimal partnerBookingPrice(
            PartnerListingAttribution attribution,
            String type,
            OffsetDateTime start,
            OffsetDateTime end,
            BigDecimal clientPrice,
            int rooms) {
        if (attribution.listingId() == null) return clientPrice;
        long days = Math.max(1, java.time.temporal.ChronoUnit.DAYS.between(
                start.toLocalDate(), end.toLocalDate()));
        BigDecimal price = switch (type) {
            // The partner's own tax and fees rate, as the app shows it.
            case "hotel" -> attribution.price()
                    .multiply(BigDecimal.valueOf(days))
                    .multiply(BigDecimal.valueOf(rooms))
                    .multiply(BigDecimal.ONE.add(
                            attribution.taxAndFeesPercentage().movePointLeft(2)));
            case "car" -> {
                Map<String, Object> fees = jdbc.queryForMap("""
                        SELECT COALESCE(attributes ->> 'insurance_fee', '4') AS insurance_fee,
                               COALESCE(attributes ->> 'service_fee', '10') AS service_fee
                        FROM partner_listings WHERE id = ?
                        """, attribution.listingId());
                // Listings saved before fees were validated may hold
                // negative values; never let a fee reduce the rental price.
                yield attribution.price().multiply(BigDecimal.valueOf(days))
                        .add(decimal(fees.get("insurance_fee")).max(BigDecimal.ZERO))
                        .add(decimal(fees.get("service_fee")).max(BigDecimal.ZERO));
            }
            default -> attribution.price();
        };
        return price.setScale(2, RoundingMode.HALF_UP);
    }

    // ── Scoutly AI travel packages ───────────────────────────────────────

    /**
     * Live price of a partner flight for the given travelers and cabin, with
     * the same rule as {@code /bookings/confirm} before seat and extra fees.
     */
    public BigDecimal quoteFlight(long listingId, String seatClass, int passengers) {
        if (passengers < 1 || passengers > 9) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "passengers must be between 1 and 9");
        }
        Map<String, Object> listing = flightListing(listingId, false);
        if (integer(listing.get("seats_available"), 0) < passengers) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Insufficient available flight seats");
        }
        return flightFare(listing, seatClass)
                .multiply(BigDecimal.valueOf(passengers))
                .multiply(BigDecimal.ONE.add(FlightSeatConfiguration.TAX_RATE))
                .add(FlightSeatConfiguration.BOOKING_FEE)
                .setScale(2, RoundingMode.HALF_UP);
    }

    /** Live price of a partner hotel stay or car rental, as {@code POST /bookings} charges it. */
    public BigDecimal quotePartnerListing(
            long listingId, String type, OffsetDateTime start, OffsetDateTime end) {
        PartnerListingAttribution attribution =
                partnerListingAttribution(Long.toString(listingId), type);
        return partnerBookingPrice(attribution, type, start, end, BigDecimal.ZERO);
    }

    /** The successful, still unlinked simulated payment for a package (null if none sent). */
    public Map<String, Object> lockPackagePayment(Map<String, Object> body, long userId) {
        Long attemptId = lockSuccessfulPaymentAttempt(body, userId);
        if (attemptId == null) return null;
        Map<String, Object> attempt = new LinkedHashMap<>(jdbc.queryForMap(
                "SELECT id, amount, currency FROM payment_attempts WHERE id = ?", attemptId));
        attempt.put("id", attemptId);
        return attempt;
    }

    public void linkPackagePayment(long attemptId, long userId, long packageBookingId) {
        linkPaymentAttemptToBooking(attemptId, userId, packageBookingId);
    }

    /**
     * A payment opened for the trip request that went through, also when the
     * app was closed before it could report it. Null when there is none.
     */
    public Long paidForTripRequest(long requestId, HttpServletRequest request) {
        for (String session : jdbc.queryForList("""
                SELECT session_id FROM payment_attempts
                WHERE trip_request_id = ? AND user_id = ? AND provider = 'mypay'
                ORDER BY (status = 'success') DESC, id DESC LIMIT 5
                """, String.class, requestId, requireUserId(request))) {
            Map<String, Object> attempt = paymentAttempt(session, request);
            if (Boolean.TRUE.equals(attempt.get("paid"))) {
                return number(attempt.get("attempt_id"));
            }
        }
        return null;
    }

    /** Spends the payment on the trip request and returns its amount and currency. */
    public Map<String, Object> usePaymentForTripRequest(
            long attemptId, long userId, long requestId, BigDecimal totalUsd) {
        lockSuccessfulPaymentAttempt(Map.of("payment_attempt_id", attemptId), userId, requestId);
        // The amount of a payment opened for this request was checked at its
        // checkout; the exchange rate may have changed since.
        if (jdbc.update("""
                UPDATE payment_attempts SET trip_request_id = ?
                WHERE id = ? AND user_id = ? AND trip_request_id IS NULL
                """, requestId, attemptId, userId) > 0) {
            requirePaymentCovers(attemptId, totalUsd, true);
        }
        return jdbc.queryForMap(
                "SELECT amount, currency FROM payment_attempts WHERE id = ?", attemptId);
    }

    public boolean paymentLedgerAvailable() {
        return paymentAttemptsTableAvailable();
    }

    public void notifyPackageBooking(
            long userId, long packageBookingId, String reference,
            String bodyEn, String bodyAr) {
        insertUserNotification(
                userId,
                "ai-package:" + packageBookingId,
                "booking",
                "Travel package confirmed",
                "تم تأكيد الباقة السياحية",
                bodyEn,
                bodyAr,
                "booking",
                packageBookingId,
                reference);
    }

    private record PartnerListingAttribution(
            Long partnerId, Long listingId, BigDecimal price,
            BigDecimal taxAndFeesPercentage) {}

    private void reserveHotelRooms(Long listingId, int roomCount) {
        if (!adjustListingInventory(listingId, "hotel_rooms", roomCount, false)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "HOTEL_SOLD_OUT");
        }
    }

    private void restoreHotelRooms(Object rawListingId, int roomCount) {
        if (rawListingId == null || roomCount < 1) return;
        if (!adjustListingInventory(number(rawListingId), "hotel_rooms", roomCount, true)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Could not restore hotel room inventory");
        }
    }

    private void reserveCar(Long listingId) {
        if (!adjustListingInventory(listingId, "car_vehicles", 1, false)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "CAR_SOLD_OUT");
        }
    }

    private void restoreCar(Object rawListingId) {
        if (rawListingId != null
                && !adjustListingInventory(number(rawListingId), "car_vehicles", 1, true)) {
            LOG.warn("Could not return the car of listing {} to its inventory", rawListingId);
        }
    }

    private void reserveFlightSeats(Long listingId, int passengerCount) {
        if (listingId == null) return;
        if (!adjustListingInventory(listingId, "flight_seats", passengerCount, false)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Insufficient available flight seats");
        }
    }

    private void restoreFlightSeats(Object rawListingId, int passengerCount) {
        if (rawListingId == null || text(rawListingId).isBlank()) return;
        long listingId = number(rawListingId);
        if (!adjustListingInventory(listingId, "flight_seats", passengerCount, true)) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Could not restore flight inventory");
        }
    }

    private boolean adjustListingInventory(
            Long listingId, String inventoryKind, int amount, boolean restore) {
        if (listingId == null || amount < 1) return false;
        Boolean updated = jdbc.queryForObject(
                "SELECT public.zentrip_adjust_listing_inventory(?, ?, ?, ?)",
                Boolean.class,
                listingId,
                inventoryKind,
                amount,
                restore);
        return Boolean.TRUE.equals(updated);
    }

    private long requireUserId(HttpServletRequest request) {
        Object userId = request.getAttribute("authUserId");
        if (!(userId instanceof Number number)) throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
        return number.longValue();
    }

    /**
     * Returns false only when the database positively reports that the
     * payment ledger migration has not been applied.
     */
    private boolean paymentAttemptsTableAvailable() {
        try {
            Boolean exists = jdbc.queryForObject(
                    "SELECT to_regclass('public.payment_attempts') IS NOT NULL",
                    Boolean.class);
            return !Boolean.FALSE.equals(exists);
        } catch (org.springframework.dao.DataAccessException exception) {
            LOG.warn("Could not check payment ledger migration status", exception);
            return true;
        }
    }

    private Long lockSuccessfulPaymentAttempt(Map<String, Object> body, long userId) {
        return lockSuccessfulPaymentAttempt(body, userId, null);
    }

    private Long lockSuccessfulPaymentAttempt(
            Map<String, Object> body, long userId, Long tripRequestId) {
        Object rawId = body.get("payment_attempt_id");
        if (rawId == null || text(rawId).isBlank()) return null;
        long attemptId;
        try {
            attemptId = Long.parseLong(text(rawId));
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Invalid payment_attempt_id");
        }
        List<Map<String, Object>> rows = jdbc.queryForList("""
                SELECT status, is_simulation, booking_id, trip_id, transfer_id,
                       (to_jsonb(payment_attempts) ->> 'trip_request_id')::bigint
                           AS trip_request_id
                FROM payment_attempts
                WHERE id = ? AND user_id = ?
                FOR UPDATE
                """, attemptId, userId);
        if (rows.isEmpty()) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND,
                    "Payment attempt not found for this account");
        }
        Map<String, Object> attempt = rows.getFirst();
        if (!"success".equals(text(attempt.get("status")))) {
            throw new ResponseStatusException(
                    HttpStatus.PAYMENT_REQUIRED, "PAYMENT_ATTEMPT_FAILED");
        }
        if (livePayments() && Boolean.TRUE.equals(attempt.get("is_simulation"))) {
            throw new ResponseStatusException(
                    HttpStatus.PAYMENT_REQUIRED, "PAYMENT_ATTEMPT_SIMULATED");
        }
        if (attempt.get("booking_id") != null || attempt.get("trip_id") != null
                || attempt.get("transfer_id") != null
                || (attempt.get("trip_request_id") != null
                    && !attempt.get("trip_request_id").equals(tripRequestId))) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Payment attempt is already linked");
        }
        return attemptId;
    }

    private void linkPaymentAttemptToBooking(long attemptId, long userId, long bookingId) {
        int updated = jdbc.update("""
                UPDATE payment_attempts
                SET booking_id = ?
                WHERE id = ? AND user_id = ? AND status = 'success'
                  AND booking_id IS NULL AND trip_id IS NULL AND transfer_id IS NULL
                """, bookingId, attemptId, userId);
        requirePaymentAttemptLink(updated);
    }

    private void linkPaymentAttemptToTrip(long attemptId, long userId, long tripId) {
        int updated = jdbc.update("""
                UPDATE payment_attempts
                SET trip_id = ?
                WHERE id = ? AND user_id = ? AND status = 'success'
                  AND booking_id IS NULL AND trip_id IS NULL AND transfer_id IS NULL
                """, tripId, attemptId, userId);
        requirePaymentAttemptLink(updated);
    }

    private void linkPaymentAttemptToTransfer(long attemptId, long userId, long transferId) {
        int updated = jdbc.update("""
                UPDATE payment_attempts
                SET transfer_id = ?
                WHERE id = ? AND user_id = ? AND status = 'success'
                  AND booking_id IS NULL AND trip_id IS NULL AND transfer_id IS NULL
                """, transferId, attemptId, userId);
        requirePaymentAttemptLink(updated);
    }

    private static void requirePaymentAttemptLink(int updated) {
        if (updated != 1) {
            throw new ResponseStatusException(
                    HttpStatus.CONFLICT, "Payment attempt could not be linked");
        }
    }

    private static final java.util.regex.Pattern ISO_DATE =
            java.util.regex.Pattern.compile("^\\d{4}-\\d{2}-\\d{2}$");
    private static final java.util.regex.Pattern PASSPORT =
            java.util.regex.Pattern.compile("^[A-Z0-9]{5,20}$");

    /**
     * Traveler details entered at checkout (optional for older clients).
     * When [seatedCount] >= 0 the number of non-infant travelers must match
     * the booked seats. Only known fields are kept.
     */
    private static List<Map<String, Object>> validatedPassengers(
            Object raw,
            int seatedCount) {
        if (raw == null) return List.of();
        if (!(raw instanceof List<?> values) || values.size() > 18) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "passengers must be a list of up to 18 travelers");
        }
        List<Map<String, Object>> passengers = new ArrayList<>();
        int seated = 0;
        int adults = 0;
        int infants = 0;
        for (Object value : values) {
            if (!(value instanceof Map<?, ?> row)) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "Invalid passenger");
            }
            String type = text(row.get("type")).trim().toLowerCase(Locale.ROOT);
            if (!Set.of("adult", "child", "infant").contains(type)) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "Invalid passenger type");
            }
            String name = text(row.get("name")).trim();
            String nationality = text(row.get("nationality")).trim();
            String passport = text(row.get("passport_number")).trim().toUpperCase(Locale.ROOT);
            String gender = text(row.get("gender")).trim().toUpperCase(Locale.ROOT);
            String issuingCountry = text(row.get("passport_issuing_country"))
                    .trim().toUpperCase(Locale.ROOT);
            String dob = text(row.get("date_of_birth")).trim();
            String expiry = text(row.get("passport_expiry")).trim();
            String email = text(row.get("email")).trim();
            String phone = text(row.get("phone")).trim();
            if (name.isEmpty() || name.length() > 120
                    || nationality.isEmpty() || nationality.length() > 60
                    || !PASSPORT.matcher(passport).matches()
                    || !ISO_DATE.matcher(dob).matches()
                    || !ISO_DATE.matcher(expiry).matches()
                    || (!gender.isEmpty() && !Set.of("M", "F", "X").contains(gender))
                    || (!issuingCountry.isEmpty()
                            && !issuingCountry.matches("^[A-Z]{2}$"))
                    || email.length() > 254 || phone.length() > 20) {
                throw new ResponseStatusException(
                        HttpStatus.UNPROCESSABLE_ENTITY, "Invalid passenger details");
            }
            Map<String, Object> passenger = new LinkedHashMap<>();
            passenger.put("type", type);
            passenger.put("name", name);
            passenger.put("date_of_birth", dob);
            if (!gender.isEmpty()) passenger.put("gender", gender);
            passenger.put("nationality", nationality);
            passenger.put("passport_number", passport);
            if (!issuingCountry.isEmpty()) {
                passenger.put("passport_issuing_country", issuingCountry);
            }
            passenger.put("passport_expiry", expiry);
            if (!email.isEmpty()) passenger.put("email", email);
            if (!phone.isEmpty()) passenger.put("phone", phone);
            String seat = text(row.get("seat")).trim().toUpperCase(Locale.ROOT);
            if (!seat.isEmpty() && !"infant".equals(type)) passenger.put("seat", seat);
            passengers.add(passenger);
            if ("infant".equals(type)) infants++; else seated++;
            if ("adult".equals(type)) adults++;
        }
        if (infants > adults) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Each infant must travel with an adult");
        }
        if (seatedCount >= 0 && !passengers.isEmpty() && seated != seatedCount) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "Passengers must match the booked seats");
        }
        return passengers;
    }

    private long insert(String sql, Object... args) {
        KeyHolder keyHolder = new GeneratedKeyHolder();
        jdbc.update((PreparedStatementCreator) connection -> {
            PreparedStatement statement = connection.prepareStatement(sql, new String[]{"id"});
            for (int i = 0; i < args.length; i++) statement.setObject(i + 1, args[i]);
            return statement;
        }, keyHolder);
        Number key = keyHolder.getKey();
        if (key == null) throw new IllegalStateException("Insert did not return an ID");
        return key.longValue();
    }

    private static String required(Map<String, Object> body, String key) {
        String value = text(body.get(key));
        if (value.isBlank()) throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, key + " is required");
        return value;
    }

    private static Map<String, Object> validationError(String field, String message) {
        return Map.of(
                "message", "The given data was invalid.",
                "errors", Map.of(field, List.of(message)));
    }

    private static String text(Object value) {
        return value == null ? "" : value.toString();
    }

    private static String value(Map<String, Object> body, String key, String fallback) {
        return body.get(key) == null ? fallback : text(body.get(key));
    }

    private static String value(Object value, String fallback) {
        return value == null ? fallback : value.toString();
    }

    private static BigDecimal nonNegativePrice(Object value) {
        BigDecimal price = decimal(value);
        if (price.signum() < 0) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "price must not be negative");
        }
        return price;
    }

    /** The admin-set entry fee of the active curated monument with this name, if any. */
    private BigDecimal curatedMonumentFee(String title) {
        String name = text(title).trim();
        if (name.isEmpty()) return null;
        List<BigDecimal> fees = jdbc.queryForList("""
                SELECT entry_fee FROM tourist_monuments
                WHERE is_active = TRUE AND entry_fee IS NOT NULL
                  AND (LOWER(title) = LOWER(?) OR (name_ar <> '' AND name_ar = ?))
                ORDER BY entry_fee DESC
                LIMIT 1
                """, BigDecimal.class, name, name);
        return fees.isEmpty() ? null : fees.get(0);
    }

    private static BigDecimal decimal(Object value) {
        if (value == null || text(value).isBlank()) return BigDecimal.ZERO;
        try {
            return new BigDecimal(text(value));
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Invalid numeric value");
        }
    }

    private static int integer(Object value, int fallback) {
        if (value == null) return fallback;
        try {
            return Integer.parseInt(text(value));
        } catch (NumberFormatException exception) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Invalid integer value");
        }
    }

    private static boolean bool(Object value, boolean fallback) {
        if (value == null) return fallback;
        if (value instanceof Boolean flag) return flag;
        String text = value.toString().toLowerCase();
        return text.equals("true") || text.equals("1") || text.equals("yes");
    }

    private static long number(Object value) {
        return value instanceof Number number ? number.longValue() : Long.parseLong(text(value));
    }

    private static OffsetDateTime dateTime(String value) {
        try {
            return OffsetDateTime.parse(value)
                    .withOffsetSameInstant(ZoneOffset.UTC);
        } catch (DateTimeParseException ignored) {
            try {
                return LocalDateTime.parse(value).atOffset(ZoneOffset.UTC);
            } catch (DateTimeParseException ignoredLocalDateTime) {
                try {
                    return LocalDate.parse(value).atStartOfDay().atOffset(ZoneOffset.UTC);
                } catch (DateTimeParseException invalidDate) {
                    throw new ResponseStatusException(
                            HttpStatus.UNPROCESSABLE_ENTITY, "Invalid date or time");
                }
            }
        }
    }
}
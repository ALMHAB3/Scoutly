package com.scoutly.api;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.ConcurrentHashMap;
import java.io.IOException;
import java.io.OutputStream;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;

import com.fasterxml.jackson.databind.ObjectMapper;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.dao.DataAccessException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.servlet.mvc.method.annotation.StreamingResponseBody;

import jakarta.servlet.http.HttpServletRequest;

@RestController
@RequestMapping("/api/ai")
public class AiChatController {
    private static final Logger LOG = LoggerFactory.getLogger(AiChatController.class);
    private static final int MAX_MESSAGE_LENGTH = 4000;
    private static final int HISTORY_LIMIT = 10;
    private static final int STORED_MESSAGE_LIMIT = 40;
    private static final long CANCELLATION_TTL_MILLIS = 180_000;
    private static final long STREAM_HEARTBEAT_INTERVAL_SECONDS = 10;
    private static final ObjectMapper JSON = new ObjectMapper();
    private static final ScheduledExecutorService STREAM_HEARTBEATS =
            Executors.newScheduledThreadPool(2, runnable -> {
                Thread thread = new Thread(runnable, "zen-chat-heartbeat");
                thread.setDaemon(true);
                return thread;
            });

    private final JdbcTemplate jdbc;
    private final GoogleGeminiChatService gemini;
    private final ZenTravelTools travelTools;
    private final TransactionTemplate transaction;
    /** Whether ai_chat_messages.payload exists (migration 20261201); null = not checked yet. */
    private volatile Boolean payloadColumn;
    private volatile long payloadColumnCheckedAt;
    private final Map<String, Long> cancelledRequests = new ConcurrentHashMap<>();

    /** Gemini is billed per request, so each account has an hourly and a daily allowance. */
    static final int CHAT_MESSAGES_PER_HOUR = 30;
    static final int CHAT_MESSAGES_PER_DAY = 150;
    private final ApiController.HourlyLimiter hourlyChat =
            new ApiController.HourlyLimiter(CHAT_MESSAGES_PER_HOUR);
    private final ApiController.HourlyLimiter dailyChat = new ApiController.HourlyLimiter(
            CHAT_MESSAGES_PER_DAY, java.time.Duration.ofDays(1));
    private SharedRateLimiter sharedLimits;

    @Autowired(required = false)
    void setSharedRateLimiter(SharedRateLimiter sharedLimits) {
        this.sharedLimits = sharedLimits;
    }

    private boolean chatAllowed(long userId) {
        String key = Long.toString(userId);
        if (!hourlyChat.tryAcquire(key) || !dailyChat.tryAcquire(key)) return false;
        return sharedLimits == null
                || (sharedLimits.tryAcquire("chat-hour", key, java.time.Duration.ofHours(1),
                        CHAT_MESSAGES_PER_HOUR)
                    && sharedLimits.tryAcquire("chat-day", key, java.time.Duration.ofDays(1),
                        CHAT_MESSAGES_PER_DAY));
    }

    @Autowired
    public AiChatController(
            JdbcTemplate jdbc,
            GoogleGeminiChatService gemini,
            ObjectProvider<ZenTravelTools> travelTools,
            ObjectProvider<PlatformTransactionManager> transactionManagers) {
        this.jdbc = jdbc;
        this.gemini = gemini;
        this.travelTools = travelTools.getIfAvailable();
        PlatformTransactionManager transactionManager = transactionManagers.getIfAvailable();
        this.transaction = transactionManager == null
                ? null : new TransactionTemplate(transactionManager);
    }

    AiChatController(
            JdbcTemplate jdbc,
            GoogleGeminiChatService gemini,
            PlatformTransactionManager transactionManager) {
        this(jdbc, gemini, null, transactionManager);
    }

    AiChatController(
            JdbcTemplate jdbc,
            GoogleGeminiChatService gemini,
            ZenTravelTools travelTools,
            PlatformTransactionManager transactionManager) {
        this.jdbc = jdbc;
        this.gemini = gemini;
        this.travelTools = travelTools;
        this.transaction = new TransactionTemplate(transactionManager);
    }

    @PostMapping(value = "/chat", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
    public ResponseEntity<StreamingResponseBody> chat(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String message = text(body.get("message")).trim();
        String sessionId = text(body.get("session_id")).trim();
        String requestId = text(body.get("request_id")).trim();
        String language = "ar".equalsIgnoreCase(text(body.get("language"))) ? "ar" : "en";

        if (message.isBlank() || message.length() > MAX_MESSAGE_LENGTH) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY,
                    "The message is required and must be 4000 characters or fewer.");
        }
        if (!sessionId.matches("[A-Za-z0-9_-]{1,100}")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "A valid session_id is required.");
        }
        if (!requestId.matches("[A-Za-z0-9_-]{1,100}")) {
            throw new ResponseStatusException(
                    HttpStatus.UNPROCESSABLE_ENTITY, "A valid request_id is required.");
        }
        if (!chatAllowed(userId)) {
            throw new ResponseStatusException(
                    HttpStatus.TOO_MANY_REQUESTS, "CHAT_LIMIT_REACHED");
        }

        String cancellationKey = cancellationKey(userId, sessionId, requestId);
        if (consumeCancellation(cancellationKey)) {
            return ResponseEntity.noContent().<StreamingResponseBody>build();
        }

        List<Map<String, Object>> rows;
        try {
            rows = new ArrayList<>(jdbc.queryForList("""
                    SELECT role, content FROM ai_chat_messages
                    WHERE user_id = ? AND session_id = ?
                    ORDER BY id DESC LIMIT ?
                """, userId, sessionId, HISTORY_LIMIT));
        } catch (DataAccessException exception) {
            LOG.warn("Scoutly chat history is unavailable for user {}. Continuing without history.",
                    userId, exception);
            rows = new ArrayList<>();
        }
        Collections.reverse(rows);

        List<GoogleGeminiChatService.ChatTurn> turns = new ArrayList<>();
        for (Map<String, Object> row : rows) {
            turns.add(new GoogleGeminiChatService.ChatTurn(
                    text(row.get("role")), text(row.get("content"))));
        }
        turns.add(new GoogleGeminiChatService.ChatTurn("user", message));

        String context;
        try {
            context = travelPreferenceContext(userId);
        } catch (DataAccessException exception) {
            LOG.warn("Scoutly travel preferences are unavailable for user {}.", userId, exception);
            context = "";
        }
        String locationContext = currentLocationContext(body);
        if (!locationContext.isBlank()) {
            context = context.isBlank()
                    ? locationContext
                    : context + "; " + locationContext;
        }
        String preferenceContext = context;
        StreamingResponseBody responseBody = new ChatStreamResponse(
                userId,
                sessionId,
                message,
                cancellationKey,
                turns,
                language,
                preferenceContext,
                sharedLocation(body));
        return ResponseEntity.ok()
                .contentType(MediaType.TEXT_EVENT_STREAM)
                .header("Cache-Control", "no-cache, no-transform")
                // Shows in the browser's network tab that this server has the language check.
                .header("X-Scoutly-Reply-Language", toolLanguage(turns, language))
                .body(responseBody);
    }

    /** The package card and price note follow the message, like the reply. */
    private static String toolLanguage(
            List<GoogleGeminiChatService.ChatTurn> turns, String appLanguage) {
        String detected = GoogleGeminiChatService.messageLanguage(
                turns.get(turns.size() - 1).text(), appLanguage);
        return detected.isEmpty() ? appLanguage : detected;
    }

    private final class ChatStreamResponse implements StreamingResponseBody {
        private final long userId;
        private final String sessionId;
        private final String message;
        private final String cancellationKey;
        private final List<GoogleGeminiChatService.ChatTurn> turns;
        private final String language;
        private final String context;
        private final double[] location;

        private ChatStreamResponse(
                long userId,
                String sessionId,
                String message,
                String cancellationKey,
                List<GoogleGeminiChatService.ChatTurn> turns,
                String language,
                String context,
                double[] location) {
            this.userId = userId;
            this.sessionId = sessionId;
            this.message = message;
            this.cancellationKey = cancellationKey;
            this.turns = turns;
            this.language = language;
            this.context = context;
            this.location = location;
        }

        @Override
        public void writeTo(OutputStream output) throws IOException {
            AiChatController.this.streamReply(
                    output,
                    userId,
                    sessionId,
                    message,
                    cancellationKey,
                    turns,
                    language,
                    context,
                    location);
        }
    }

    private void streamReply(
            OutputStream output,
            long userId,
            String sessionId,
            String message,
            String cancellationKey,
            List<GoogleGeminiChatService.ChatTurn> turns,
            String language,
            String context,
            double[] location) throws IOException {
        StringBuilder reply = new StringBuilder();
        AtomicBoolean outputFailed = new AtomicBoolean();
        writeComment(output, "connected");
        ScheduledFuture<?> heartbeat = STREAM_HEARTBEATS.scheduleAtFixedRate(
                () -> writeHeartbeat(output, outputFailed),
                STREAM_HEARTBEAT_INTERVAL_SECONDS,
                STREAM_HEARTBEAT_INTERVAL_SECONDS,
                TimeUnit.SECONDS);
        ZenTravelTools.Session tools =
                travelTools == null ? null : travelTools.session(
                        userId, toolLanguage(turns, language), location);
        try {
            java.util.function.Consumer<String> onDelta = delta -> {
                if (outputFailed.get()) {
                    throw new UncheckedIOException(new IOException("Scoutly chat client disconnected"));
                }
                reply.append(delta);
                try {
                    writeEvent(output, "token", Map.of("text", delta));
                } catch (IOException exception) {
                    outputFailed.set(true);
                    throw new UncheckedIOException(exception);
                }
            };
            if (tools == null) {
                gemini.streamReply(turns, language, context, onDelta);
            } else {
                gemini.streamReply(turns, language, context, onDelta, tools);
            }
            if (consumeCancellation(cancellationKey)) return;
            Map<String, Object> travelPackage = tools == null ? null : tools.proposedPackage();
            if (travelPackage != null) writeEvent(output, "package", travelPackage);
            Map<String, Object> itinerary = tools == null ? null : tools.plannedItinerary();
            if (itinerary != null) writeEvent(output, "itinerary", itinerary);
            try {
                persistConversation(userId, sessionId, message, reply.toString(),
                        messagePayload(travelPackage, itinerary));
            } catch (DataAccessException exception) {
                LOG.warn("Scoutly chat response could not be persisted for user {}.", userId,
                        exception);
            }
            writeEvent(output, "done", Map.of());
        } catch (ResponseStatusException exception) {
            if (!outputFailed.get()) {
                writeEvent(output, "error", Map.of(
                        "message", exception.getReason() == null
                                ? "Scoutly could not complete the request. Please retry."
                                : exception.getReason()));
            }
        } catch (UncheckedIOException exception) {
            throw exception.getCause();
        } catch (RuntimeException exception) {
            LOG.error("Scoutly chat stream failed unexpectedly for user {}", userId, exception);
            if (!outputFailed.get()) {
                writeEvent(output, "error", Map.of(
                        "message", "Scoutly could not complete the request. Please retry."));
            }
        } finally {
            heartbeat.cancel(false);
        }
    }

    /** Package fields stay at the top level, as saved before; the plan has its own key. */
    private static Map<String, Object> messagePayload(
            Map<String, Object> travelPackage, Map<String, Object> itinerary) {
        if (itinerary == null) return travelPackage;
        Map<String, Object> payload = new java.util.LinkedHashMap<>();
        if (travelPackage != null) payload.putAll(travelPackage);
        payload.put("itinerary", itinerary);
        return payload;
    }

    private static void writeEvent(OutputStream output, String event, Map<String, ?> data)
            throws IOException {
        String payload = JSON.writeValueAsString(data);
        synchronized (output) {
            output.write(("event: " + event + "\ndata: " + payload + "\n\n")
                    .getBytes(StandardCharsets.UTF_8));
            output.flush();
        }
    }

    private static void writeComment(OutputStream output, String comment) throws IOException {
        synchronized (output) {
            output.write((": " + comment + "\n\n").getBytes(StandardCharsets.UTF_8));
            output.flush();
        }
    }

    private static void writeHeartbeat(OutputStream output, AtomicBoolean outputFailed) {
        if (outputFailed.get()) return;
        try {
            writeComment(output, "keep-alive");
        } catch (IOException exception) {
            outputFailed.set(true);
        }
    }

    private void setLocal(String name, String value) {
        jdbc.queryForObject("SELECT set_config(?, ?, true)", String.class, name, value);
    }

    private void persistConversation(
            long userId, String sessionId, String message, String reply,
            Map<String, Object> payload) {
        Runnable persist = () -> {
            if (payload != null && hasPayloadColumn()) {
                String payloadJson;
                try {
                    payloadJson = JSON.writeValueAsString(payload);
                } catch (com.fasterxml.jackson.core.JsonProcessingException exception) {
                    throw new IllegalStateException(exception);
                }
                jdbc.update("""
                        INSERT INTO ai_chat_messages (user_id, session_id, role, content, payload)
                        VALUES (?, ?, 'user', ?, NULL), (?, ?, 'model', ?, CAST(? AS JSONB))
                        """, userId, sessionId, message, userId, sessionId, reply, payloadJson);
            } else {
                jdbc.update("""
                        INSERT INTO ai_chat_messages (user_id, session_id, role, content)
                        VALUES (?, ?, 'user', ?), (?, ?, 'model', ?)
                        """, userId, sessionId, message, userId, sessionId, reply);
            }
            trimHistory(userId, sessionId);
        };
        if (transaction == null) {
            persist.run();
            return;
        }
        transaction.executeWithoutResult(status -> {
            jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
            setLocal("app.auth_role", "customer");
            setLocal("app.user_id", Long.toString(userId));
            setLocal("app.partner_id", "");
            persist.run();
        });
    }

    /**
     * The package card is stored only once migration 20261201 adds the column;
     * until then the reply text is saved as before. Rechecked every 5 minutes.
     */
    private boolean hasPayloadColumn() {
        long now = System.currentTimeMillis();
        Boolean known = payloadColumn;
        if (known != null && (known || now - payloadColumnCheckedAt < 300_000)) return known;
        boolean exists;
        try {
            exists = Boolean.TRUE.equals(jdbc.queryForObject("""
                    SELECT EXISTS (
                        SELECT 1 FROM information_schema.columns
                        WHERE table_schema = 'public' AND table_name = 'ai_chat_messages'
                          AND column_name = 'payload')
                    """, Boolean.class));
        } catch (DataAccessException exception) {
            exists = false;
        }
        if (!exists && !Boolean.FALSE.equals(known)) {
            LOG.warn("ai_chat_messages.payload is missing; apply migration "
                    + "20261201_ai_chat_message_payload.sql to keep package cards in chat history");
        }
        payloadColumn = exists;
        payloadColumnCheckedAt = now;
        return exists;
    }

    @PostMapping("/chat/cancel")
    public ResponseEntity<Void> cancel(
            @RequestBody Map<String, Object> body,
            HttpServletRequest request) {
        long userId = requireUserId(request);
        String sessionId = text(body.get("session_id")).trim();
        String requestId = text(body.get("request_id")).trim();
        if (!sessionId.matches("[A-Za-z0-9_-]{1,100}")
                || !requestId.matches("[A-Za-z0-9_-]{1,100}")) {
            throw new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, "Invalid cancellation request");
        }

        long now = System.currentTimeMillis();
        cancelledRequests.entrySet().removeIf(entry -> entry.getValue() < now);
        cancelledRequests.put(cancellationKey(userId, sessionId, requestId),
                now + CANCELLATION_TTL_MILLIS);
        return ResponseEntity.noContent().build();
    }

    private boolean consumeCancellation(String key) {
        Long expiresAt = cancelledRequests.remove(key);
        return expiresAt != null && expiresAt >= System.currentTimeMillis();
    }

    private static String cancellationKey(long userId, String sessionId, String requestId) {
        return userId + ":" + sessionId + ":" + requestId;
    }

    private String travelPreferenceContext(long userId) {
        List<Map<String, Object>> preferences = jdbc.queryForList("""
                SELECT budget_level, travel_pace, trip_duration_days, travelers,
                       interests, preferred_destination
                FROM travel_preferences WHERE user_id = ?
                """, userId);
        if (preferences.isEmpty()) return "";

        Map<String, Object> profile = preferences.getFirst();
        return "budget level=" + text(profile.get("budget_level"))
                + "; travel pace=" + text(profile.get("travel_pace"))
                + tripLength(profile.get("trip_duration_days"))
                + "; travelers=" + text(profile.get("travelers"))
                + "; interests=" + text(profile.get("interests"))
                + "; preferred destination=" + text(profile.get("preferred_destination"));
    }

    /** Left out when it is the stored default, which the traveler may never have chosen. */
    private static String tripLength(Object days) {
        return days instanceof Number number && number.intValue() == ItineraryService.UNSTATED_DAYS
                ? "" : "; preferred trip length=" + text(days) + " days";
    }

    private static String currentLocationContext(Map<String, Object> body) {
        if (!Boolean.TRUE.equals(body.get("location_requested"))) return "";

        double[] point = sharedLocation(body);
        if (point != null) {
            String place = locationDescription((Map<?, ?>) body.get("current_location"));
            return "current device coordinates: latitude=" + point[0] + ", longitude=" + point[1]
                    + (place.isBlank() ? "" : "; reverse-geocoded place: " + place)
                    + ". Treat the reverse-geocoded place as authoritative; do not infer a different country. "
                    + "Do not claim a precise address or live nearby businesses from coordinates alone";
        }
        return "the user asked for location-based help, but current device location is unavailable; "
                + "do not guess their location and ask for their city or area";
    }

    /** The valid device coordinates the user asked to use, or null. */
    private static double[] sharedLocation(Map<String, Object> body) {
        if (!Boolean.TRUE.equals(body.get("location_requested"))
                || !(body.get("current_location") instanceof Map<?, ?> location)
                || !(location.get("latitude") instanceof Number latitude)
                || !(location.get("longitude") instanceof Number longitude)
                || !(Math.abs(latitude.doubleValue()) <= 90)
                || !(Math.abs(longitude.doubleValue()) <= 180)) {
            return null;
        }
        return new double[] {latitude.doubleValue(), longitude.doubleValue()};
    }

    private static String locationDescription(Map<?, ?> location) {
        List<String> parts = new ArrayList<>();
        addLocationPart(parts, "district", location.get("sub_locality"));
        addLocationPart(parts, "city", location.get("locality"));
        addLocationPart(parts, "region", location.get("administrative_area"));
        addLocationPart(parts, "country", location.get("country"));
        addLocationPart(parts, "country code", location.get("country_code"));
        return String.join(", ", parts);
    }

    private static void addLocationPart(List<String> parts, String label, Object value) {
        if (value instanceof String text && !text.isBlank()) {
            parts.add(label + "=" + text.trim());
        }
    }

    private void trimHistory(long userId, String sessionId) {
        jdbc.update("""
                DELETE FROM ai_chat_messages
                WHERE user_id = ? AND session_id = ? AND id NOT IN (
                    SELECT id FROM (
                        SELECT id FROM ai_chat_messages
                        WHERE user_id = ? AND session_id = ?
                        ORDER BY id DESC LIMIT ?
                    ) AS recent_messages
                )
                """, userId, sessionId, userId, sessionId, STORED_MESSAGE_LIMIT);
    }

    private static long requireUserId(HttpServletRequest request) {
        Object userId = request.getAttribute("authUserId");
        if (!(userId instanceof Number number)) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unauthenticated");
        }
        return number.longValue();
    }

    private static String text(Object value) {
        return value == null ? "" : value.toString();
    }
}
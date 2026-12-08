package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

import java.io.IOException;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.net.HttpURLConnection;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * DPAY payment gateway (https://dpay.ly), following the contract of the
 * official SDK (github.com/ditsly/dpay-php, "raw per-method surface"):
 * {@code POST /api/payment/sessions/open}, {@code POST /api/payment/sessions/verify}
 * and {@code GET /api/payment/sessions/{id}} with a Bearer integration token.
 * A sandbox token ({@code sb_tk_…}) uses the {@code /api/sandbox} paths.
 *
 * <p>Scoutly uses it for the bank wallets Plutu does not offer: Yusr Pay
 * (National Commercial Bank, {@code yousrpay}) and Masrafi Pay (Jumhouria
 * Bank, {@code masrefypay}). Both take the customer's bank card number and
 * confirm with a code sent by SMS. Amounts are Libyan dinars.
 */
@Component
public class DPayClient {
    private static final Logger LOG = LoggerFactory.getLogger(DPayClient.class);
    private static final ObjectMapper JSON = new ObjectMapper();
    static final String SANDBOX_TOKEN_PREFIX = "sb_tk_";
    /** MITF card numbers: 7, 9 or 10 digits. */
    static final java.util.regex.Pattern MITF_CARD = java.util.regex.Pattern.compile("^(\\d{7}|\\d{9}|\\d{10})$");
    /** A 9-digit MITF card starts with its bank's prefix. */
    static final Map<String, String> MITF_BANK_PREFIX = Map.of("masrefypay", "11", "yousrpay", "33");

    /** A DPAY answer. {@code ok} means HTTP 2xx. */
    public record Response(
            boolean ok,
            int httpStatus,
            Long sessionId,
            String status,
            BigDecimal amount,
            BigDecimal total,
            String txId,
            String message) {

        static Response unreachable() {
            return new Response(false, 0, null, null, null, null, null,
                    "The payment gateway could not be reached");
        }

        /** What the customer is debited: the 3-decimal total rounded to 2, half away from zero. */
        BigDecimal charge() {
            return total == null ? null : total.setScale(2, RoundingMode.HALF_UP);
        }
    }

    private final String baseUrl;
    private final String token;
    private final RestClient http;

    public DPayClient(
            @Value("${scoutly.dpay.base-url:https://dpay.ly}") String baseUrl,
            @Value("${scoutly.dpay.api-token:}") String token) {
        String url = baseUrl == null || baseUrl.isBlank() ? "https://dpay.ly" : baseUrl.trim();
        while (url.endsWith("/")) url = url.substring(0, url.length() - 1);
        this.baseUrl = url;
        this.token = token == null ? "" : token.trim();
        // Like the SDK: never follow a redirect (a 307/308 would re-send the
        // payment body wherever Location points).
        SimpleClientHttpRequestFactory requests = new SimpleClientHttpRequestFactory() {
            @Override
            protected void prepareConnection(HttpURLConnection connection, String method) throws IOException {
                super.prepareConnection(connection, method);
                connection.setInstanceFollowRedirects(false);
            }
        };
        requests.setConnectTimeout(5_000);
        requests.setReadTimeout(30_000);
        this.http = RestClient.builder().requestFactory(requests).build();
    }

    public boolean configured() {
        return !token.isEmpty();
    }

    boolean sandbox() {
        return token.startsWith(SANDBOX_TOKEN_PREFIX);
    }

    private String prefix() {
        return sandbox() ? "/api/sandbox" : "/api";
    }

    /**
     * Opens a MITF bank-card payment ({@code yousrpay} or {@code masrefypay});
     * the bank sends the customer a code by SMS. The idempotency key (1–64
     * characters) makes a retried open return the same session.
     */
    public Response openMitf(String payMethod, BigDecimal amountLyd, String cardNumber,
                             String description, String idempotencyKey) {
        if (!MITF_BANK_PREFIX.containsKey(payMethod)) {
            throw new IllegalArgumentException("Unsupported DPAY method " + payMethod);
        }
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("pay_method", payMethod);
        body.put("amount", amount(amountLyd));
        body.put("card_number", cardNumber);
        if (description != null && !description.isBlank()) {
            body.put("data", Map.of("description",
                    description.length() > 255 ? description.substring(0, 255) : description));
        }
        return send(HttpMethod.POST, "/payment/sessions/open", body, idempotencyKey);
    }

    /** Confirms a session with the customer's SMS code. Never retried automatically. */
    public Response verify(long sessionId, String otp) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("session_id", sessionId);
        body.put("otp", otp);
        return send(HttpMethod.POST, "/payment/sessions/verify", body, null);
    }

    /** The authoritative state of a session. */
    public Response session(long sessionId) {
        return send(HttpMethod.GET, "/payment/sessions/" + sessionId, null, null);
    }

    /** Whether a card number fits the bank's MITF wallet (format and, for 9 digits, bank prefix). */
    static boolean validMitfCard(String payMethod, String cardNumber) {
        String prefix = MITF_BANK_PREFIX.get(payMethod);
        if (prefix == null || cardNumber == null || !MITF_CARD.matcher(cardNumber).matches()) return false;
        return cardNumber.length() != 9 || cardNumber.startsWith(prefix);
    }

    private Response send(HttpMethod method, String path, Map<String, Object> body, String idempotencyKey) {
        if (!configured()) throw new IllegalStateException("DPAY is not configured");
        try {
            RestClient.RequestBodySpec request = http.method(method)
                    .uri(baseUrl + prefix() + path)
                    .accept(MediaType.APPLICATION_JSON)
                    .header("Accept-Language", "ar")
                    .header("Authorization", "Bearer " + token);
            if (idempotencyKey != null) {
                if (idempotencyKey.isEmpty() || idempotencyKey.length() > 64) {
                    throw new IllegalArgumentException("Idempotency-Key must be 1..64 characters");
                }
                request.header("Idempotency-Key", idempotencyKey);
            }
            if (body != null) request.contentType(MediaType.APPLICATION_JSON).body(body);
            return request.exchange((req, response) -> parse(
                    response.getStatusCode().value(),
                    new String(response.getBody().readAllBytes(), StandardCharsets.UTF_8)));
        } catch (IllegalArgumentException exception) {
            throw exception;
        } catch (RuntimeException exception) {
            LOG.warn("DPAY {} {} failed: {}", method, path, exception.toString());
            return Response.unreachable();
        }
    }

    static Response parse(int httpStatus, String body) {
        boolean ok = httpStatus >= 200 && httpStatus < 300;
        JsonNode json;
        try {
            json = JSON.readTree(body == null || body.isBlank() ? "{}" : body);
        } catch (IOException exception) {
            return new Response(false, httpStatus, null, null, null, null, null,
                    "The payment gateway sent an unreadable answer");
        }
        if (ok && (httpStatus >= 300 || !json.isObject())) ok = false;
        JsonNode payment = json.path("payment");
        String txId = text(json.path("tx_id"));
        if (txId == null) txId = text(payment.path("tx_id"));
        String message = text(json.path("message"));
        if (message == null) message = text(json.path("detail"));
        return new Response(
                ok,
                httpStatus,
                json.path("session_id").canConvertToLong() ? json.path("session_id").asLong() : null,
                text(json.path("status")),
                decimal(json.path("amount")),
                decimal(json.path("total")),
                txId,
                message);
    }

    static String amount(BigDecimal amountLyd) {
        return amountLyd.setScale(2, RoundingMode.UP).toPlainString();
    }

    private static BigDecimal decimal(JsonNode node) {
        if (node == null || node.isMissingNode() || node.isNull()) return null;
        try {
            return new BigDecimal(node.asText());
        } catch (NumberFormatException exception) {
            return null;
        }
    }

    private static String text(JsonNode node) {
        if (node == null || node.isMissingNode() || node.isNull()) return null;
        String value = node.asText();
        return value.isBlank() ? null : value;
    }
}

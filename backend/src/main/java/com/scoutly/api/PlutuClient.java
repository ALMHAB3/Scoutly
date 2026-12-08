package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.StringJoiner;

/**
 * Plutu payment gateway (https://plutu.ly), following the contract of the
 * official SDK (github.com/getplutu/plutu-php):
 * {@code POST {base}/transaction/{gateway}/{action}} with form fields and the
 * {@code X-API-KEY} and {@code Authorization: Bearer} headers. Amounts are in
 * Libyan dinars.
 *
 * <p>Not configured (no API key or access token) means the app keeps the
 * payment simulator.
 */
@Component
public class PlutuClient {
    private static final Logger LOG = LoggerFactory.getLogger(PlutuClient.class);
    private static final ObjectMapper JSON = new ObjectMapper();

    /** Signed fields of the hosted-page return, per gateway, as the SDK checks them. */
    static final Map<String, List<String>> RETURN_FIELDS = Map.of(
            "localbankcards", List.of(
                    "gateway", "approved", "canceled", "invoice_no", "amount", "transaction_id"),
            "mpgs", List.of(
                    "gateway", "approved", "canceled", "amount", "currency",
                    "invoice_no", "transaction_id"));

    /** A Plutu API answer. {@code ok} is Plutu's own success flag (status 200). */
    public record Response(
            boolean ok,
            int httpStatus,
            String processId,
            String transactionId,
            String redirectUrl,
            String errorCode,
            String errorMessage) {

        static Response unreachable() {
            return new Response(false, 0, null, null, null, "GATEWAY_UNREACHABLE",
                    "The payment gateway could not be reached");
        }
    }

    private final String baseUrl;
    private final String apiKey;
    private final String accessToken;
    private final String secretKey;
    private final RestClient http;

    public PlutuClient(
            @Value("${scoutly.plutu.base-url:https://api.plutus.ly/api/v1}") String baseUrl,
            @Value("${scoutly.plutu.api-key:}") String apiKey,
            @Value("${scoutly.plutu.access-token:}") String accessToken,
            @Value("${scoutly.plutu.secret-key:}") String secretKey) {
        this.baseUrl = trimTrailingSlash(baseUrl);
        this.apiKey = apiKey == null ? "" : apiKey.trim();
        this.accessToken = accessToken == null ? "" : accessToken.trim();
        this.secretKey = secretKey == null ? "" : secretKey.trim();
        SimpleClientHttpRequestFactory requests = new SimpleClientHttpRequestFactory();
        requests.setConnectTimeout(10_000);
        requests.setReadTimeout(45_000);
        this.http = RestClient.builder().requestFactory(requests).build();
    }

    /** Whether real payments are on: the API key and access token are set. */
    public boolean configured() {
        return !apiKey.isEmpty() && !accessToken.isEmpty();
    }

    /** Hosted card pages also need the secret key to trust the return. */
    public boolean canVerifyReturns() {
        return !secretKey.isEmpty();
    }

    // ── Sadad (Libyana) ───────────────────────────────────────────────────

    public Response sadadVerify(String mobileNumber, int birthYear, BigDecimal amountLyd) {
        return post("sadadapi", "verify", form(
                "mobile_number", mobileNumber,
                "birth_year", Integer.toString(birthYear),
                "amount", amount(amountLyd)));
    }

    public Response sadadConfirm(
            String processId, String code, BigDecimal amountLyd, String invoiceNo, String customerIp) {
        return post("sadadapi", "confirm", confirmForm(processId, code, amountLyd, invoiceNo, customerIp));
    }

    // ── Edfali (Madar) ────────────────────────────────────────────────────

    public Response edfaliVerify(String mobileNumber, BigDecimal amountLyd) {
        return post("edfali", "verify", form(
                "mobile_number", mobileNumber,
                "amount", amount(amountLyd)));
    }

    public Response edfaliConfirm(
            String processId, String code, BigDecimal amountLyd, String invoiceNo, String customerIp) {
        return post("edfali", "confirm", confirmForm(processId, code, amountLyd, invoiceNo, customerIp));
    }

    // ── Hosted card pages ─────────────────────────────────────────────────

    /** {@code gateway} is "localbankcards" (Libyan bank cards) or "mpgs" (Visa / Mastercard). */
    public Response hostedPage(
            String gateway, BigDecimal amountLyd, String invoiceNo, String returnUrl,
            String lang, String customerIp) {
        if (!RETURN_FIELDS.containsKey(gateway)) {
            throw new IllegalArgumentException("Unsupported hosted gateway " + gateway);
        }
        MultiValueMap<String, String> form = form(
                "amount", amount(amountLyd),
                "invoice_no", invoiceNo,
                "return_url", returnUrl);
        if (lang != null && !lang.isBlank()) form.add("lang", lang);
        if (customerIp != null && !customerIp.isBlank()) form.add("customer_ip", customerIp);
        return post(gateway, "confirm", form);
    }

    /**
     * Whether a hosted-page return really comes from Plutu: the upper-case
     * hex HMAC-SHA256, keyed with the secret key, of the gateway's signed
     * fields in the order they arrived, encoded like PHP's http_build_query.
     */
    public boolean validReturnSignature(String gateway, List<Map.Entry<String, String>> parameters) {
        List<String> fields = RETURN_FIELDS.get(gateway);
        if (fields == null || secretKey.isEmpty()) return false;
        String hashed = null;
        StringJoiner signed = new StringJoiner("&");
        for (Map.Entry<String, String> parameter : parameters) {
            if ("hashed".equals(parameter.getKey())) {
                hashed = parameter.getValue();
            } else if (fields.contains(parameter.getKey())) {
                signed.add(phpUrlEncode(parameter.getKey()) + "=" + phpUrlEncode(parameter.getValue()));
            }
        }
        if (hashed == null || hashed.isBlank()) return false;
        String expected = hmacSha256Upper(secretKey, signed.toString());
        return MessageDigest.isEqual(
                expected.getBytes(StandardCharsets.US_ASCII),
                hashed.trim().getBytes(StandardCharsets.US_ASCII));
    }

    // ── Transport ─────────────────────────────────────────────────────────

    private Response post(String gateway, String action, MultiValueMap<String, String> form) {
        if (!configured()) throw new IllegalStateException("Plutu is not configured");
        String url = baseUrl + "/transaction/" + gateway + "/" + action;
        try {
            return http.post()
                    .uri(url)
                    .contentType(MediaType.APPLICATION_FORM_URLENCODED)
                    .accept(MediaType.APPLICATION_JSON)
                    .header("X-API-KEY", apiKey)
                    .header("Authorization", "Bearer " + accessToken)
                    .body(form)
                    .exchange((request, response) -> parse(
                            response.getStatusCode().value(),
                            new String(response.getBody().readAllBytes(), StandardCharsets.UTF_8)));
        } catch (RuntimeException exception) {
            LOG.warn("Plutu {}/{} failed: {}", gateway, action, exception.toString());
            return Response.unreachable();
        }
    }

    static Response parse(int httpStatus, String body) {
        JsonNode json;
        try {
            json = JSON.readTree(body == null || body.isBlank() ? "{}" : body);
        } catch (java.io.IOException exception) {
            return new Response(false, httpStatus, null, null, null, "INVALID_RESPONSE",
                    "The payment gateway sent an unreadable answer");
        }
        JsonNode result = json.path("result");
        boolean ok = httpStatus >= 200 && httpStatus < 300
                && json.path("status").asInt(httpStatus) == 200
                && !json.hasNonNull("error");
        JsonNode error = json.path("error");
        String errorCode = ok ? null : textOrNull(error.path("code"));
        String errorMessage = ok ? null : textOrNull(error.path("message"));
        if (!ok && errorCode == null) errorCode = "HTTP_" + httpStatus;
        return new Response(
                ok,
                httpStatus,
                textOrNull(result.path("process_id")),
                textOrNull(result.path("transaction_id")),
                textOrNull(result.path("redirect_url")),
                errorCode,
                errorMessage);
    }

    private static MultiValueMap<String, String> confirmForm(
            String processId, String code, BigDecimal amountLyd, String invoiceNo, String customerIp) {
        MultiValueMap<String, String> form = form(
                "process_id", processId,
                "code", code,
                "amount", amount(amountLyd),
                "invoice_no", invoiceNo);
        if (customerIp != null && !customerIp.isBlank()) form.add("customer_ip", customerIp);
        return form;
    }

    private static MultiValueMap<String, String> form(String... pairs) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        for (int index = 0; index < pairs.length; index += 2) {
            form.add(pairs[index], pairs[index + 1]);
        }
        return form;
    }

    static String amount(BigDecimal amountLyd) {
        return amountLyd.setScale(2, RoundingMode.UP).toPlainString();
    }

    /** PHP urlencode(): like URLEncoder, but '*' is encoded too. */
    static String phpUrlEncode(String value) {
        return URLEncoder.encode(value == null ? "" : value, StandardCharsets.UTF_8)
                .replace("*", "%2A");
    }

    static String hmacSha256Upper(String key, String data) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(key.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            return HexFormat.of().formatHex(mac.doFinal(data.getBytes(StandardCharsets.UTF_8)))
                    .toUpperCase(Locale.ROOT);
        } catch (GeneralSecurityException exception) {
            throw new IllegalStateException(exception);
        }
    }

    private static String textOrNull(JsonNode node) {
        if (node == null || node.isMissingNode() || node.isNull()) return null;
        String text = node.asText();
        return text.isBlank() ? null : text;
    }

    private static String trimTrailingSlash(String url) {
        String value = url == null || url.isBlank() ? "https://api.plutus.ly/api/v1" : url.trim();
        while (value.endsWith("/")) value = value.substring(0, value.length() - 1);
        return value;
    }
}

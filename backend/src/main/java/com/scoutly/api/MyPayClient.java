package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;
import org.springframework.web.util.UriComponentsBuilder;

import java.io.IOException;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.net.HttpURLConnection;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;

/**
 * MyPay payment gateway (https://mypay.ly), following the merchant API as
 * MyPay's integrations use it (the Odoo provider github.com/BlueTech-ly/mypay-odoo
 * and MyPay's WooCommerce plugin):
 * <ol>
 *   <li>{@code POST {base}/authentication/token} with the Client ID and Secret ID
 *       gives a one-time access token;</li>
 *   <li>{@code POST {base}/payment/create} (Bearer) gives the hosted
 *       {@code payment_url} and the payment {@code token};</li>
 *   <li>{@code GET {base}/payment/status?token=&custom=} (Basic auth) is the
 *       authoritative status.</li>
 * </ol>
 * The customer pays on MyPay's page (Sadad, Edfaali, Yusr Pay, Masrafi Pay…),
 * or in the app with MyPay's Flutter package after
 * {@code POST {base}/checkout/sessions}; only the status enquiry, made by this
 * server, decides the outcome.
 * Amounts are Libyan dinars.
 */
@Component
public class MyPayClient {
    private static final Logger LOG = LoggerFactory.getLogger(MyPayClient.class);
    private static final ObjectMapper JSON = new ObjectMapper();
    static final String LIVE_URL = "https://mypay.ly/pay/api/v1";
    static final String SANDBOX_URL = "https://mypay.ly/pay/sandbox/api/v1";
    static final Set<String> PAID = Set.of("success");
    static final Set<String> NOT_PAID = Set.of("cancel", "canceled", "cancelled", "failed", "expired");

    /** A MyPay answer: {@code ok} means HTTP 2xx with a JSON object. Fields come from {@code data}. */
    public record Response(
            boolean ok,
            int httpStatus,
            String token,
            String paymentUrl,
            String status,
            BigDecimal amount,
            String currency,
            String transactionId,
            String message) {

        static Response unreachable() {
            return new Response(false, 0, null, null, null, null, null, null,
                    "The payment gateway could not be reached");
        }

        boolean paid() {
            return ok && status != null && PAID.contains(status.toLowerCase(java.util.Locale.ROOT));
        }

        boolean notPaid() {
            return ok && status != null && NOT_PAID.contains(status.toLowerCase(java.util.Locale.ROOT));
        }
    }

    /**
     * What MyPay's Flutter package needs to take one payment. It lives for
     * minutes and holds none of the merchant's keys.
     */
    public record NativeSession(String id, String token, String environment) {
        /** The token stays out of logs. */
        @Override
        public String toString() {
            return "NativeSession[id=" + id + ", environment=" + environment + "]";
        }
    }

    private final String baseUrl;
    private final String clientId;
    private final String secretId;
    private final RestClient http;

    public MyPayClient(
            @Value("${scoutly.mypay.base-url:" + LIVE_URL + "}") String baseUrl,
            @Value("${scoutly.mypay.client-id:}") String clientId,
            @Value("${scoutly.mypay.secret-id:}") String secretId) {
        String url = baseUrl == null || baseUrl.isBlank() ? LIVE_URL : baseUrl.trim();
        while (url.endsWith("/")) url = url.substring(0, url.length() - 1);
        this.baseUrl = url;
        this.clientId = clientId == null ? "" : clientId.trim();
        this.secretId = secretId == null ? "" : secretId.trim();
        // Never follow a redirect: it would re-send credentials elsewhere.
        SimpleClientHttpRequestFactory requests = new SimpleClientHttpRequestFactory() {
            @Override
            protected void prepareConnection(HttpURLConnection connection, String method) throws IOException {
                super.prepareConnection(connection, method);
                connection.setInstanceFollowRedirects(false);
            }
        };
        requests.setConnectTimeout(10_000);
        requests.setReadTimeout(30_000);
        this.http = RestClient.builder().requestFactory(requests).build();
    }

    /** Whether the Client ID and Secret ID are set. */
    public boolean configured() {
        return !clientId.isEmpty() && !secretId.isEmpty();
    }

    /**
     * Creates a hosted payment. {@code gateway} is MyPay's alias (sadad,
     * edfali, yasr-pay, masrafi-pay…), so the customer lands on that method;
     * {@code custom} is our session id, echoed by the status enquiry.
     */
    public Response createPayment(BigDecimal amountLyd, String gateway, String custom,
                                  String returnUrl, String cancelUrl, String phone) {
        return create(amountLyd, gateway, custom, returnUrl, cancelUrl, phone, false).payment();
    }

    private Created create(BigDecimal amountLyd, String gateway, String custom, String returnUrl,
                           String cancelUrl, String phone, boolean inApp) {
        if (!configured()) throw new IllegalStateException("MyPay is not configured");
        Map<String, Object> credentials = new LinkedHashMap<>();
        credentials.put("client_id", clientId);
        credentials.put("secret_id", secretId);
        Response auth = post("/authentication/token", credentials, null);
        String accessToken = auth.ok() ? auth.token() : null;
        if (accessToken == null) {
            return new Created(auth.ok()
                    ? new Response(false, auth.httpStatus(), null, null, null, null, null, null,
                            "Access token not found in the MyPay answer") : auth, null);
        }
        Map<String, Object> payment = new LinkedHashMap<>();
        payment.put("amount", amount(amountLyd));
        payment.put("currency", "LYD");
        payment.put("return_url", returnUrl);
        payment.put("cancel_url", cancelUrl);
        payment.put("custom", custom);
        if (gateway != null && !gateway.isBlank()) payment.put("payment_gateway", gateway);
        if (phone != null && phone.matches("09[0-9]{8}")) payment.put("phone", phone);
        Response created = post("/payment/create", payment, accessToken);
        return new Created(created, inApp && created.ok() && created.token() != null
                ? openNativeSession(created.token(), accessToken) : null);
    }

    /** A payment and, when MyPay opened one, its in-app checkout. */
    public record Created(Response payment, NativeSession inApp) { }

    /**
     * {@link #createPayment} for a customer paying inside the app. The session
     * is null when MyPay does not open one (or this is neither MyPay's live nor
     * sandbox API): the payment's hosted page still works.
     */
    public Created createNativePayment(BigDecimal amountLyd, String gateway, String custom,
                                       String returnUrl, String cancelUrl, String phone) {
        return create(amountLyd, gateway, custom, returnUrl, cancelUrl, phone, true);
    }

    /** {@code accessToken} must be the one that created the payment. */
    private NativeSession openNativeSession(String paymentToken, String accessToken) {
        // The package knows only these two addresses.
        String environment = baseUrl.endsWith("/pay/sandbox/api/v1") ? "sandbox"
                : baseUrl.endsWith("/pay/api/v1") ? "production" : null;
        if (environment == null) return null;
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("payment_token", paymentToken);
        body.put("mode", "native");
        return post("/checkout/sessions", body, accessToken, (httpStatus, answer) -> {
            JsonNode data = JSON.readTree(answer).path("data");
            String id = text(data.path("session_id"));
            String token = text(data.path("session_token"));
            boolean opened = httpStatus >= 200 && httpStatus < 300 && id != null && token != null;
            if (!opened) LOG.warn("MyPay did not open an in-app checkout (HTTP {})", httpStatus);
            return opened ? new NativeSession(id, token, environment) : null;
        });
    }

    /** The authoritative status of a payment, by its token and/or our reference. */
    public Response status(String token, String custom) {
        if (!configured()) throw new IllegalStateException("MyPay is not configured");
        UriComponentsBuilder uri = UriComponentsBuilder.fromUriString(baseUrl + "/payment/status");
        if (token != null && !token.isBlank()) uri.queryParam("token", token);
        if (custom != null && !custom.isBlank()) uri.queryParam("custom", custom);
        String basic = Base64.getEncoder().encodeToString(
                (clientId + ":" + secretId).getBytes(StandardCharsets.UTF_8));
        try {
            return http.get()
                    .uri(uri.encode().build().toUri())
                    .accept(MediaType.APPLICATION_JSON)
                    .header("Authorization", "Basic " + basic)
                    .exchange((request, response) -> parse(
                            response.getStatusCode().value(),
                            new String(response.getBody().readAllBytes(), StandardCharsets.UTF_8)));
        } catch (RuntimeException exception) {
            LOG.warn("MyPay payment/status failed: {}", exception.toString());
            return Response.unreachable();
        }
    }

    private interface Reader<T> {
        T read(int httpStatus, String body) throws IOException;
    }

    private Response post(String path, Map<String, Object> body, String bearer) {
        Response answer = post(path, body, bearer, MyPayClient::parse);
        return answer == null ? Response.unreachable() : answer;
    }

    /** Null when MyPay could not be reached. */
    private <T> T post(String path, Map<String, Object> body, String bearer, Reader<T> reader) {
        try {
            RestClient.RequestBodySpec request = http.post()
                    .uri(baseUrl + path)
                    .accept(MediaType.APPLICATION_JSON)
                    .contentType(MediaType.APPLICATION_JSON);
            if (bearer != null) request.header("Authorization", "Bearer " + bearer);
            return request.body(body).exchange((req, response) -> reader.read(
                    response.getStatusCode().value(),
                    new String(response.getBody().readAllBytes(), StandardCharsets.UTF_8)));
        } catch (RuntimeException exception) {
            LOG.warn("MyPay {} failed: {}", path, exception.toString());
            return null;
        }
    }

    static Response parse(int httpStatus, String body) {
        JsonNode json;
        try {
            json = JSON.readTree(body == null || body.isBlank() ? "{}" : body);
        } catch (IOException exception) {
            return new Response(false, httpStatus, null, null, null, null, null, null,
                    "The payment gateway sent an unreadable answer");
        }
        boolean ok = httpStatus >= 200 && httpStatus < 300 && json.isObject();
        JsonNode data = json.path("data");
        String token = text(data.path("token"));
        if (token == null) token = text(data.path("access_token"));
        String transactionId = text(data.path("trx_ref"));
        if (transactionId == null) transactionId = text(data.path("transaction_id"));
        return new Response(
                ok,
                httpStatus,
                token,
                text(data.path("payment_url")),
                text(data.path("status")),
                decimal(data.path("amount")),
                text(data.path("currency")),
                transactionId,
                errorMessage(json));
    }

    /** MyPay errors: {"message":{"error":[…]}} or {"message":"…"}. */
    private static String errorMessage(JsonNode json) {
        JsonNode message = json.path("message");
        JsonNode error = message.path("error");
        if (error.isArray() && !error.isEmpty()) {
            StringBuilder joined = new StringBuilder();
            error.forEach(item -> joined.append(joined.isEmpty() ? "" : " ").append(item.asText()));
            return joined.toString();
        }
        if (error.isTextual() && !error.asText().isBlank()) return error.asText();
        return message.isTextual() ? text(message) : null;
    }

    static String amount(BigDecimal amountLyd) {
        return amountLyd.setScale(2, RoundingMode.UP).toPlainString();
    }

    private static BigDecimal decimal(JsonNode node) {
        if (node == null || node.isMissingNode() || node.isNull()) return null;
        try {
            return new BigDecimal(node.asText().trim());
        } catch (NumberFormatException exception) {
            return null;
        }
    }

    private static String text(JsonNode node) {
        if (node == null || node.isMissingNode() || node.isNull() || node.isContainerNode()) return null;
        String value = node.asText();
        return value.isBlank() ? null : value;
    }
}

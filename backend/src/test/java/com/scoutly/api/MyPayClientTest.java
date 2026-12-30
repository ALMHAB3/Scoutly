package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.junit.jupiter.api.Assertions.*;

/** Answers follow the samples in MyPay's Odoo provider tests (github.com/BlueTech-ly/mypay-odoo). */
class MyPayClientTest {
    private static final ObjectMapper JSON = new ObjectMapper();
    private HttpServer server;
    private final List<Map<String, String>> seen = new CopyOnWriteArrayList<>();

    @AfterEach
    void stop() {
        if (server != null) server.stop(0);
    }

    private String start(Map<String, Map.Entry<Integer, String>> answers) throws Exception {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", exchange -> {
            String path = exchange.getRequestURI().getPath();
            seen.add(Map.of(
                    "method", exchange.getRequestMethod(),
                    "path", path,
                    "query", String.valueOf(exchange.getRequestURI().getRawQuery()),
                    "authorization", String.valueOf(exchange.getRequestHeaders().getFirst("Authorization")),
                    "body", new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8)));
            Map.Entry<Integer, String> answer = answers.getOrDefault(path, Map.entry(404, "{\"message\":\"Not found\"}"));
            byte[] bytes = answer.getValue().getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(answer.getKey(), bytes.length == 0 ? -1 : bytes.length);
            if (bytes.length > 0) exchange.getResponseBody().write(bytes);
            exchange.close();
        });
        server.start();
        return "http://127.0.0.1:" + server.getAddress().getPort() + "/pay/sandbox/api/v1/";
    }

    @Test
    void configuredOnlyWithClientIdAndSecretId() {
        assertFalse(new MyPayClient("", "", "").configured());
        assertFalse(new MyPayClient("", "id", "").configured());
        assertTrue(new MyPayClient("", "id", "secret").configured());
    }

    @Test
    void createsAHostedPaymentWithAOneTimeToken() throws Exception {
        String base = start(Map.of(
                "/pay/sandbox/api/v1/authentication/token", Map.entry(200,
                        "{\"data\":{\"access_token\":\"one-time\"}}"),
                "/pay/sandbox/api/v1/payment/create", Map.entry(200,
                        "{\"data\":{\"token\":\"ABC123XYZ789\",\"payment_url\":"
                                + "\"https://mypay.ly/pay/sandbox/v1/user/payment/preview/ABC123XYZ789\"}}")));
        MyPayClient mypay = new MyPayClient(base, "client", "secret");
        MyPayClient.Response created = mypay.createPayment(new BigDecimal("160.001"), "yasr-pay",
                "mp_1", "https://api.test/api/payments/mypay/return?session_id=mp_1",
                "https://api.test/api/payments/mypay/return?session_id=mp_1&canceled=1", "0913632323");
        assertTrue(created.ok());
        assertEquals("ABC123XYZ789", created.token());
        assertTrue(created.paymentUrl().startsWith("https://mypay.ly/"));

        JsonNode credentials = JSON.readTree(seen.get(0).get("body"));
        assertEquals("client", credentials.path("client_id").asText());
        assertEquals("secret", credentials.path("secret_id").asText());
        Map<String, String> create = seen.get(1);
        assertEquals("Bearer one-time", create.get("authorization"));
        JsonNode payment = JSON.readTree(create.get("body"));
        assertEquals("160.01", payment.path("amount").asText());
        assertEquals("LYD", payment.path("currency").asText());
        assertEquals("yasr-pay", payment.path("payment_gateway").asText());
        assertEquals("mp_1", payment.path("custom").asText());
        assertEquals("0913632323", payment.path("phone").asText());
        assertTrue(payment.path("cancel_url").asText().endsWith("&canceled=1"));
    }

    private static MyPayClient.Created nativePayment(String base) {
        return new MyPayClient(base, "client", "secret").createNativePayment(
                BigDecimal.TEN, "sadad", "mp_1", "https://a/r", "https://a/c", null);
    }

    private static final Map.Entry<Integer, String> TOKEN = Map.entry(200,
            "{\"data\":{\"access_token\":\"one-time\"}}");
    private static final Map.Entry<Integer, String> CREATED = Map.entry(200,
            "{\"data\":{\"token\":\"ABC123XYZ789\",\"payment_url\":\"https://mypay.ly/pay/ABC\"}}");

    /** docs.mypay.ly: the session takes the access token that created the payment. */
    @Test
    void opensANativeSessionWithTheTokenThatCreatedThePayment() throws Exception {
        String base = start(Map.of(
                "/pay/sandbox/api/v1/authentication/token", TOKEN,
                "/pay/sandbox/api/v1/payment/create", CREATED,
                "/pay/sandbox/api/v1/checkout/sessions", Map.entry(200, """
                        {"message":{"code":200,"success":["SESSION_CREATED"]},
                         "data":{"session_id":"ncs_01","session_token":"tok_1","expires_in":600,
                                 "payment_token":"ABC123XYZ789","amount":"10.00","currency":"LYD",
                                 "available_gateways":[{"alias":"sadad","name":"SADAD"}]},
                         "type":"success"}""")));
        MyPayClient.Created created = nativePayment(base);
        assertEquals("ABC123XYZ789", created.payment().token());
        assertEquals(new MyPayClient.NativeSession("ncs_01", "tok_1", "sandbox"), created.inApp());
        assertFalse(created.toString().contains("tok_1"));
        assertEquals(List.of("authentication/token", "payment/create", "checkout/sessions"),
                seen.stream().map(call -> call.get("path").substring("/pay/sandbox/api/v1/".length()))
                        .toList());
        assertEquals("Bearer one-time", seen.get(1).get("authorization"));
        assertEquals("Bearer one-time", seen.get(2).get("authorization"));
        JsonNode body = JSON.readTree(seen.get(2).get("body"));
        assertEquals("ABC123XYZ789", body.path("payment_token").asText());
        assertEquals("native", body.path("mode").asText());
    }

    @Test
    void thePaymentStillCountsWhenNoNativeSessionOpens() throws Exception {
        String base = start(Map.of(
                "/pay/sandbox/api/v1/authentication/token", TOKEN,
                "/pay/sandbox/api/v1/payment/create", CREATED,
                "/pay/sandbox/api/v1/checkout/sessions", Map.entry(200,
                        "{\"data\":{\"session_id\":\"ncs_01\"}}")));
        MyPayClient.Created created = nativePayment(base);
        assertTrue(created.payment().ok());
        assertNull(created.inApp());
        assertFalse(nativePayment("http://127.0.0.1:1/pay/api/v1").payment().ok());
        assertNull(nativePayment("http://127.0.0.1:1/pay/api/v1").inApp());
    }

    @Test
    void refusedCredentialsStopBeforeCreatingAPayment() throws Exception {
        String base = start(Map.of("/pay/sandbox/api/v1/authentication/token", Map.entry(422,
                "{\"message\":{\"error\":[\"Invalid credentials\"]}}")));
        MyPayClient.Response refused = new MyPayClient(base, "client", "wrong")
                .createPayment(BigDecimal.TEN, "sadad", "mp_2", "https://a/r", "https://a/c", null);
        assertFalse(refused.ok());
        assertEquals(422, refused.httpStatus());
        assertEquals("Invalid credentials", refused.message());
        assertEquals(1, seen.size());
    }

    @Test
    void unauthorizedCredentialsAreReportedByStatus() throws Exception {
        String base = start(Map.of("/pay/sandbox/api/v1/authentication/token", Map.entry(401,
                "{\"message\":\"Unauthenticated\"}")));
        MyPayClient.Response refused = new MyPayClient(base, "client", "wrong")
                .createPayment(BigDecimal.TEN, "sadad", "mp_4", "https://a/r", "https://a/c", null);
        assertFalse(refused.ok());
        // The JDK client may drop a 401 body; the status is what matters.
        assertEquals(401, refused.httpStatus());
    }

    @Test
    void statusUsesBasicAuthAndReadsThePayment() throws Exception {
        String base = start(Map.of("/pay/sandbox/api/v1/payment/status", Map.entry(200,
                "{\"data\":{\"status\":\"success\",\"token\":\"ABC123XYZ789\",\"amount\":\"160.01\","
                        + "\"currency\":\"LYD\",\"gateway\":\"yasr-pay\",\"transaction_id\":\"ABC123XYZ789\","
                        + "\"trx_ref\":\"TRX-77\"}}")));
        MyPayClient.Response status = new MyPayClient(base, "client", "secret")
                .status("ABC123XYZ789", "mp_1");
        assertTrue(status.paid());
        assertFalse(status.notPaid());
        assertEquals(new BigDecimal("160.01"), status.amount());
        assertEquals("LYD", status.currency());
        assertEquals("TRX-77", status.transactionId());
        Map<String, String> request = seen.getFirst();
        assertEquals("GET", request.get("method"));
        assertEquals("token=ABC123XYZ789&custom=mp_1", request.get("query"));
        assertEquals("Basic " + Base64.getEncoder().encodeToString(
                "client:secret".getBytes(StandardCharsets.UTF_8)), request.get("authorization"));

        assertTrue(MyPayClient.parse(200, "{\"data\":{\"status\":\"cancelled\"}}").notPaid());
        assertFalse(MyPayClient.parse(200, "{\"data\":{\"status\":\"pending\"}}").notPaid());
        assertFalse(MyPayClient.parse(500, "{\"data\":{\"status\":\"success\"}}").paid());
    }

    @Test
    void unreachableGatewayIsAnAnswer() {
        MyPayClient.Response down = new MyPayClient("http://127.0.0.1:1/pay/api/v1", "c", "s")
                .status("t", "mp_3");
        assertFalse(down.ok());
        assertEquals(0, down.httpStatus());
    }
}

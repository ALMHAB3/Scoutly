package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.junit.jupiter.api.Assertions.*;

/** Answers are the DPAY v1 samples from the official SDK's contract fixtures. */
class DPayClientTest {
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
                    "authorization", String.valueOf(exchange.getRequestHeaders().getFirst("Authorization")),
                    "idempotency", String.valueOf(exchange.getRequestHeaders().getFirst("Idempotency-Key")),
                    "body", new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8)));
            Map.Entry<Integer, String> answer = answers.getOrDefault(path, Map.entry(404, "{\"message\":\"Not found\"}"));
            byte[] bytes = answer.getValue().getBytes(StandardCharsets.UTF_8);
            if (answer.getKey() == 307) exchange.getResponseHeaders().add("Location", "https://elsewhere.invalid/");
            exchange.sendResponseHeaders(answer.getKey(), bytes.length == 0 ? -1 : bytes.length);
            if (bytes.length > 0) exchange.getResponseBody().write(bytes);
            exchange.close();
        });
        server.start();
        return "http://127.0.0.1:" + server.getAddress().getPort();
    }

    @Test
    void configuredOnlyWithATokenAndSandboxTokensUseTheSandboxPaths() throws Exception {
        assertFalse(new DPayClient("", "").configured());
        String base = start(Map.of("/api/sandbox/payment/sessions/5", Map.entry(200,
                "{\"session_id\":5,\"status\":\"pending\",\"amount\":40.4,\"pay_method\":\"yousrpay\"}")));
        DPayClient sandbox = new DPayClient(base, "sb_tk_test");
        assertTrue(sandbox.configured());
        assertEquals("pending", sandbox.session(5).status());
        assertEquals("/api/sandbox/payment/sessions/5", seen.getFirst().get("path"));
    }

    @Test
    void opensAYusrPaySessionLikeTheSdk() throws Exception {
        String base = start(Map.of("/api/payment/sessions/open", Map.entry(200,
                "{\"message\":\"Payment session created successfully\",\"session_id\":5,"
                        + "\"status\":\"pending\",\"amount\":40,\"currency\":\"LYD\",\"fee\":1,"
                        + "\"fee_amount\":0.4,\"total\":40.405,\"pay_method\":\"yousrpay\","
                        + "\"expired_at\":\"2026-12-09T10:15:00Z\",\"data\":null}")));
        DPayClient dpay = new DPayClient(base, "12|live-token");
        DPayClient.Response opened = dpay.openMitf(
                "yousrpay", new BigDecimal("40"), "331234567", "Hotel in Tripoli", "dp_abc");
        assertTrue(opened.ok());
        assertEquals(5L, opened.sessionId());
        assertEquals("pending", opened.status());
        // PHP round(40.405, 2) = 40.41: half away from zero.
        assertEquals(new BigDecimal("40.41"), opened.charge());

        Map<String, String> request = seen.getFirst();
        assertEquals("POST", request.get("method"));
        assertEquals("Bearer 12|live-token", request.get("authorization"));
        assertEquals("dp_abc", request.get("idempotency"));
        JsonNode body = JSON.readTree(request.get("body"));
        assertEquals("yousrpay", body.path("pay_method").asText());
        assertEquals("40.00", body.path("amount").asText());
        assertEquals("331234567", body.path("card_number").asText());
        assertEquals("Hotel in Tripoli", body.path("data").path("description").asText());
    }

    @Test
    void verifyReadsThePaymentAndRefusalsKeepTheApiMessage() throws Exception {
        String base = start(Map.of(
                "/api/payment/sessions/verify", Map.entry(200,
                        "{\"message\":\"Payment verified successfully\",\"payment\":{\"id\":4,"
                                + "\"amount\":40.4,\"currency\":\"LYD\",\"status\":\"completed\","
                                + "\"pay_method\":\"masrefypay\",\"tx_id\":\"TX-9\"},\"payment_id\":4,"
                                + "\"status\":\"paid\",\"amount\":40.4,\"pay_method\":\"masrefypay\"}")));
        DPayClient dpay = new DPayClient(base, "token");
        DPayClient.Response paid = dpay.verify(4, "735120");
        assertTrue(paid.ok());
        assertEquals("paid", paid.status());
        assertEquals(new BigDecimal("40.4"), paid.amount());
        assertEquals("TX-9", paid.txId());
        JsonNode body = JSON.readTree(seen.getFirst().get("body"));
        assertEquals(4, body.path("session_id").asLong());
        assertEquals("735120", body.path("otp").asText());

        DPayClient.Response refused = DPayClient.parse(422,
                "{\"message\":\"Too many OTP attempts. Payment session locked.\"}");
        assertFalse(refused.ok());
        assertEquals("Too many OTP attempts. Payment session locked.", refused.message());
    }

    @Test
    void neverFollowsARedirectAndAnUnreachableGatewayIsAnAnswer() throws Exception {
        String base = start(Map.of("/api/payment/sessions/verify", Map.entry(307, "")));
        DPayClient.Response redirected = new DPayClient(base, "token").verify(1, "123456");
        assertFalse(redirected.ok());
        assertEquals(1, seen.size());

        DPayClient.Response down = new DPayClient("http://127.0.0.1:1", "token").verify(1, "123456");
        assertFalse(down.ok());
        assertEquals(0, down.httpStatus());
    }

    @Test
    void mitfCardNumbersFollowTheSdkRules() {
        assertTrue(DPayClient.validMitfCard("yousrpay", "1234567"));
        assertTrue(DPayClient.validMitfCard("yousrpay", "331234567"));
        assertTrue(DPayClient.validMitfCard("masrefypay", "111234567"));
        assertTrue(DPayClient.validMitfCard("masrefypay", "1234567890"));
        // 9 digits carry the bank prefix: 33 NCB (Yusr), 11 Jumhouria (Masrafi).
        assertFalse(DPayClient.validMitfCard("masrefypay", "331234567"));
        assertFalse(DPayClient.validMitfCard("yousrpay", "12345678"));
        assertFalse(DPayClient.validMitfCard("sadad", "1234567"));
    }
}

package com.scoutly.api;

import com.sun.net.httpserver.HttpServer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

import java.math.BigDecimal;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

class PlutuClientTest {
    private HttpServer server;

    @AfterEach
    void stop() {
        if (server != null) server.stop(0);
    }

    @Test
    void notConfiguredWithoutApiKeyAndAccessToken() {
        assertFalse(new PlutuClient("", "", "", "").configured());
        assertFalse(new PlutuClient("", "key", "", "").configured());
        assertTrue(new PlutuClient("", "key", "token", "").configured());
        assertFalse(new PlutuClient("", "key", "token", "").canVerifyReturns());
    }

    @Test
    void returnSignatureMatchesPhpHttpBuildQueryAndHashHmac() {
        PlutuClient plutu = new PlutuClient("", "key", "token", "secret");
        // Reference value from PHP 8: strtoupper(hash_hmac('sha256',
        // http_build_query($params), 'secret')), as the official SDK checks it.
        String phpHash = "3041DFF18D2604FE1577D7A2B0FD61A383DC54042824EB785F903292E60B0820";
        List<Map.Entry<String, String>> parameters = new ArrayList<>(List.of(
                Map.entry("gateway", "localbankcards"),
                Map.entry("approved", "1"),
                Map.entry("canceled", "0"),
                Map.entry("invoice_no", "inv-1*2 x~é"),
                Map.entry("amount", "5.00"),
                Map.entry("transaction_id", "T~1"),
                Map.entry("unsigned_extra", "ignored"),
                Map.entry("hashed", phpHash)));
        assertTrue(plutu.validReturnSignature("localbankcards", parameters));

        parameters.set(4, Map.entry("amount", "0.01"));
        assertFalse(plutu.validReturnSignature("localbankcards", parameters));
        assertFalse(plutu.validReturnSignature("mpgs", parameters));
        assertFalse(new PlutuClient("", "key", "token", "")
                .validReturnSignature("localbankcards", parameters));
        assertFalse(plutu.validReturnSignature("localbankcards", List.of(
                Map.entry("gateway", "localbankcards"), Map.entry("approved", "1"))));
    }

    @Test
    void sendsFormWithCredentialsAndReadsTheResult() throws Exception {
        List<String> seen = new ArrayList<>();
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/api/v1/transaction/sadadapi/verify", exchange -> {
            seen.add(exchange.getRequestHeaders().getFirst("X-API-KEY"));
            seen.add(exchange.getRequestHeaders().getFirst("Authorization"));
            seen.add(exchange.getRequestHeaders().getFirst("Content-Type"));
            seen.add(new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8));
            byte[] body = "{\"status\":200,\"result\":{\"process_id\":12345}}"
                    .getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(200, body.length);
            exchange.getResponseBody().write(body);
            exchange.close();
        });
        server.createContext("/api/v1/transaction/sadadapi/confirm", exchange -> {
            byte[] body = ("{\"error\":{\"status\":400,\"code\":\"INVALID_OTP\","
                    + "\"message\":\"Wrong code\"}}").getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(400, body.length);
            exchange.getResponseBody().write(body);
            exchange.close();
        });
        server.start();
        PlutuClient plutu = new PlutuClient(
                "http://127.0.0.1:" + server.getAddress().getPort() + "/api/v1/",
                "the-key", "the-token", "");

        PlutuClient.Response verify = plutu.sadadVerify(
                "0913632323", 1990, new BigDecimal("160.001"));
        assertTrue(verify.ok());
        assertEquals("12345", verify.processId());
        assertEquals("the-key", seen.get(0));
        assertEquals("Bearer the-token", seen.get(1));
        assertTrue(seen.get(2).startsWith("application/x-www-form-urlencoded"));
        assertEquals("mobile_number=0913632323&birth_year=1990&amount=160.01", seen.get(3));

        PlutuClient.Response confirm = plutu.sadadConfirm(
                "12345", "000000", new BigDecimal("160.01"), "pl_x", null);
        assertFalse(confirm.ok());
        assertEquals(400, confirm.httpStatus());
        assertEquals("INVALID_OTP", confirm.errorCode());
        assertEquals("Wrong code", confirm.errorMessage());
    }

    @Test
    void unreachableGatewayIsAnErrorNotAnException() {
        PlutuClient plutu = new PlutuClient("http://127.0.0.1:1/api/v1", "k", "t", "s");
        PlutuClient.Response answer = plutu.edfaliVerify("0921234567", BigDecimal.TEN);
        assertFalse(answer.ok());
        assertEquals(0, answer.httpStatus());
        assertEquals("GATEWAY_UNREACHABLE", answer.errorCode());
    }
}

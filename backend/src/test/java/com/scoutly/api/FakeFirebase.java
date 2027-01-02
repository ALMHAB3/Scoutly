package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpServer;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.Signature;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicInteger;

/** A stand-in for Google's sign-in and for Firebase Cloud Messaging. */
final class FakeFirebase implements AutoCloseable {
    private static final ObjectMapper JSON = new ObjectMapper();
    private static final KeyPair KEY = key();

    /** The messages Firebase took. */
    final List<JsonNode> messages = new CopyOnWriteArrayList<>();
    final AtomicInteger signIns = new AtomicInteger();
    /** Phones that removed the app. */
    final Set<String> gone = ConcurrentHashMap.newKeySet();
    volatile int answer = 200;
    volatile long expiresIn = 3600;
    private final HttpServer server;

    FakeFirebase() throws IOException {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/token", exchange -> {
            String form = URLDecoder.decode(new String(
                    exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8),
                    StandardCharsets.UTF_8);
            boolean known = form.startsWith(
                    "grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=")
                    && signed(form.substring(form.lastIndexOf('=') + 1));
            answer(exchange, known ? 200 : 400, known
                    ? "{\"access_token\":\"access-" + signIns.incrementAndGet()
                            + "\",\"expires_in\":" + expiresIn + "}"
                    : "{\"error\":\"invalid_grant\"}");
        });
        server.createContext("/v1/projects/scoutly-test/messages:send", exchange -> {
            JsonNode message = JSON.readTree(exchange.getRequestBody().readAllBytes()).path("message");
            String auth = String.valueOf(exchange.getRequestHeaders().getFirst("Authorization"));
            if (!auth.equals("Bearer access-" + signIns.get())) {
                answer(exchange, 401, "{\"error\":{\"code\":401}}");
            } else if (gone.contains(message.path("token").asText())) {
                answer(exchange, 404, """
                        {"error":{"code":404,"status":"NOT_FOUND","details":[{
                          "@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError",
                          "errorCode":"UNREGISTERED"}]}}""");
            } else {
                if (answer == 200) messages.add(message);
                answer(exchange, answer, "{}");
            }
        });
        server.start();
    }

    /** The file Google gives for the service account of a project. */
    String serviceAccount() {
        try {
            return JSON.writeValueAsString(Map.of(
                    "type", "service_account",
                    "project_id", "scoutly-test",
                    "private_key", "-----BEGIN PRIVATE KEY-----\n"
                            + Base64.getMimeEncoder(64, new byte[] {'\n'})
                                    .encodeToString(KEY.getPrivate().getEncoded())
                            + "\n-----END PRIVATE KEY-----\n",
                    "client_email", "sender@scoutly-test.example.invalid",
                    "token_uri", url() + "/token"));
        } catch (IOException exception) {
            throw new IllegalStateException(exception);
        }
    }

    FirebaseClient client() {
        return new FirebaseClient(serviceAccount(), url());
    }

    private String url() {
        return "http://127.0.0.1:" + server.getAddress().getPort();
    }

    private boolean signed(String assertion) throws IOException {
        String[] parts = assertion.split("\\.");
        JsonNode claims = JSON.readTree(Base64.getUrlDecoder().decode(parts[1]));
        long now = System.currentTimeMillis() / 1000;
        try {
            Signature signature = Signature.getInstance("SHA256withRSA");
            signature.initVerify(KEY.getPublic());
            signature.update((parts[0] + "." + parts[1]).getBytes(StandardCharsets.US_ASCII));
            return signature.verify(Base64.getUrlDecoder().decode(parts[2]))
                    && claims.path("iss").asText().equals("sender@scoutly-test.example.invalid")
                    && claims.path("aud").asText().equals(url() + "/token")
                    && claims.path("scope").asText()
                            .equals("https://www.googleapis.com/auth/firebase.messaging")
                    && claims.path("iat").asLong() <= now
                    && claims.path("exp").asLong() > now
                    && claims.path("exp").asLong() <= now + 3600;
        } catch (java.security.GeneralSecurityException exception) {
            return false;
        }
    }

    private static void answer(com.sun.net.httpserver.HttpExchange exchange, int status, String body)
            throws IOException {
        byte[] bytes = body.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", "application/json; charset=UTF-8");
        exchange.sendResponseHeaders(status, bytes.length);
        exchange.getResponseBody().write(bytes);
        exchange.close();
    }

    private static KeyPair key() {
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
            generator.initialize(2048);
            return generator.generateKeyPair();
        } catch (java.security.NoSuchAlgorithmException exception) {
            throw new IllegalStateException(exception);
        }
    }

    @Override
    public void close() {
        server.stop(0);
    }
}

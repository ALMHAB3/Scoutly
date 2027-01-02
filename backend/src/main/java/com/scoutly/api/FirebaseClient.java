package com.scoutly.api;

import com.fasterxml.jackson.core.json.JsonReadFeature;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.json.JsonMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;

import java.io.IOException;
import java.net.HttpURLConnection;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyFactory;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Instant;
import java.util.Base64;
import java.util.Map;

/**
 * Shows messages on phones through Firebase Cloud Messaging, with its HTTP v1
 * interface. It signs in with the key file of the project's service account
 * (Firebase console, Project settings, Service accounts) and is off without it;
 * see docs/PHONE_NOTIFICATIONS.md.
 */
@Component
class FirebaseClient {
    private static final Logger LOG = LoggerFactory.getLogger(FirebaseClient.class);
    /** Forms can turn the \n of the key into line breaks, which are allowed here. */
    private static final ObjectMapper JSON = JsonMapper.builder()
            .enable(JsonReadFeature.ALLOW_UNESCAPED_CONTROL_CHARS).build();
    private static final String SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
    /** The channel the app makes for its messages (phone_messaging.dart). */
    private static final String CHANNEL = "scoutly_default";

    /** {@code event} names what it tells: a phone shows each event once. */
    record Message(String title, String body, String event, Map<String, String> data) {}

    /** NO_SUCH_PHONE: the app was removed from the phone, or its address was replaced. */
    enum Delivery { SENT, NO_SUCH_PHONE, FAILED }

    private record Account(String project, String email, String tokenUrl, PrivateKey key) {}

    private final Account account;
    private final String url;
    private final RestClient http;
    private String access;
    private Instant accessEnds = Instant.EPOCH;

    FirebaseClient(
            @Value("${scoutly.firebase.service-account:}") String serviceAccount,
            @Value("${scoutly.firebase.url:https://fcm.googleapis.com}") String url) {
        this.account = account(serviceAccount);
        this.url = url;
        LOG.info(account == null ? "Messages on phones are off"
                : "Messages on phones are on, through the Firebase project {}",
                account == null ? null : account.project());
        // Never follow a redirect: it would re-send the sign-in elsewhere.
        SimpleClientHttpRequestFactory requests = new SimpleClientHttpRequestFactory() {
            @Override
            protected void prepareConnection(HttpURLConnection connection, String method) throws IOException {
                super.prepareConnection(connection, method);
                connection.setInstanceFollowRedirects(false);
            }
        };
        requests.setConnectTimeout(5_000);
        requests.setReadTimeout(10_000);
        this.http = RestClient.builder().requestFactory(requests).build();
    }

    /** Whether the key of a service account is set and can be read. */
    boolean configured() {
        return account != null;
    }

    Delivery send(String phone, Message message) {
        if (account == null) return Delivery.FAILED;
        try {
            Map<String, Object> body = Map.of("message", Map.of(
                    "token", phone,
                    "notification", Map.of("title", message.title(), "body", message.body()),
                    "data", message.data(),
                    "android", Map.of("priority", "HIGH", "notification",
                            Map.of("channel_id", CHANNEL, "tag", message.event()))));
            return http.post().uri(url + "/v1/projects/{project}/messages:send", account.project())
                    .headers(headers -> headers.setBearerAuth(access()))
                    .contentType(MediaType.APPLICATION_JSON)
                    .body(JSON.writeValueAsBytes(body))
                    .exchange((request, response) -> delivery(
                            response.getStatusCode().value(), response.getBody().readAllBytes()));
        } catch (IOException | RuntimeException exception) {
            LOG.warn("Firebase could not be asked to show a message: {}", exception.toString());
            return Delivery.FAILED;
        }
    }

    private static Delivery delivery(int status, byte[] answer) {
        if (status >= 200 && status < 300) return Delivery.SENT;
        // Google's reason; it names neither the phone nor the key.
        String reason = new String(answer, StandardCharsets.UTF_8).replaceAll("\\s+", " ");
        // 404 alone can also mean that the project is gone or wrong.
        if (status == 404 && reason.contains("UNREGISTERED")) return Delivery.NO_SUCH_PHONE;
        LOG.warn("Firebase did not take a message (HTTP {}): {}", status, reason);
        return Delivery.FAILED;
    }

    /** The access of an hour that Google gives for a request signed with the key. */
    private synchronized String access() {
        Instant now = Instant.now();
        if (now.isBefore(accessEnds)) return access;
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("grant_type", "urn:ietf:params:oauth:grant-type:jwt-bearer");
        form.add("assertion", assertion(now));
        JsonNode answer = http.post().uri(account.tokenUrl())
                .contentType(MediaType.APPLICATION_FORM_URLENCODED).body(form)
                .retrieve().body(JsonNode.class);
        if (answer == null || !answer.path("access_token").isTextual()) {
            throw new IllegalStateException("Google gave no access");
        }
        access = answer.path("access_token").asText();
        accessEnds = now.plusSeconds(answer.path("expires_in").asLong() - 60);
        return access;
    }

    private String assertion(Instant now) {
        try {
            String content = part(Map.of("alg", "RS256", "typ", "JWT")) + "."
                    + part(Map.of("iss", account.email(), "scope", SCOPE, "aud", account.tokenUrl(),
                            "iat", now.getEpochSecond(), "exp", now.getEpochSecond() + 3600));
            Signature signature = Signature.getInstance("SHA256withRSA");
            signature.initSign(account.key());
            signature.update(content.getBytes(StandardCharsets.US_ASCII));
            return content + "." + encoded(signature.sign());
        } catch (GeneralSecurityException | IOException exception) {
            throw new IllegalStateException("The request to Google could not be signed", exception);
        }
    }

    private static String part(Map<String, Object> values) throws IOException {
        return encoded(JSON.writeValueAsBytes(values));
    }

    private static String encoded(byte[] bytes) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    /** Null without a usable key, which keeps the messages off and the server running. */
    private static Account account(String file) {
        if (file == null || file.isBlank()) return null;
        try {
            JsonNode json = JSON.readTree(file);
            byte[] key = Base64.getMimeDecoder().decode(text(json, "private_key")
                    .replaceAll("-----(BEGIN|END) PRIVATE KEY-----", ""));
            return new Account(text(json, "project_id"), text(json, "client_email"),
                    text(json, "token_uri"),
                    KeyFactory.getInstance("RSA").generatePrivate(new PKCS8EncodedKeySpec(key)));
        } catch (IOException | GeneralSecurityException | RuntimeException exception) {
            // Without the cause: it can quote the key.
            LOG.error("FIREBASE_SERVICE_ACCOUNT is not the key file of a service account;"
                    + " no messages are shown on phones");
            return null;
        }
    }

    private static String text(JsonNode json, String field) {
        String value = json.path(field).asText().trim();
        if (value.isEmpty()) throw new IllegalArgumentException(field + " is missing");
        return value;
    }
}

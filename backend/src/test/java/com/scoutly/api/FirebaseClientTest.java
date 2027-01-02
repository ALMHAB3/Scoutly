package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fasterxml.jackson.databind.JsonNode;
import com.scoutly.api.FirebaseClient.Delivery;
import com.scoutly.api.FirebaseClient.Message;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.util.Map;

class FirebaseClientTest {
    private static final Message NEWS = new Message(
            "عرض جديد", "أُضيف عرض «عطلة غدامس».", "offer:1", Map.of("target_type", "offer"));
    private FakeFirebase firebase;

    @BeforeEach
    void start() throws IOException {
        firebase = new FakeFirebase();
    }

    @AfterEach
    void stop() {
        firebase.close();
    }

    @Test
    void aMessageReachesThePhoneWithWhatTheAppNeeds() {
        FirebaseClient client = firebase.client();
        assertTrue(client.configured());
        assertEquals(Delivery.SENT, client.send("phone-1", NEWS));

        JsonNode message = firebase.messages.getFirst();
        assertEquals("phone-1", message.path("token").asText());
        assertEquals("عرض جديد", message.at("/notification/title").asText());
        assertEquals("أُضيف عرض «عطلة غدامس».", message.at("/notification/body").asText());
        assertEquals("offer", message.at("/data/target_type").asText());
        // Shown at once, on the channel the app makes, and once for each event.
        assertEquals("HIGH", message.at("/android/priority").asText());
        assertEquals("scoutly_default", message.at("/android/notification/channel_id").asText());
        assertEquals("offer:1", message.at("/android/notification/tag").asText());
    }

    @Test
    void itSignsInOnceForManyMessages() {
        FirebaseClient client = firebase.client();
        client.send("phone-1", NEWS);
        client.send("phone-2", NEWS);
        assertEquals(1, firebase.signIns.get());

        firebase.expiresIn = 30;
        FirebaseClient later = firebase.client();
        assertEquals(Delivery.SENT, later.send("phone-1", NEWS));
        assertEquals(Delivery.SENT, later.send("phone-1", NEWS));
        assertEquals(3, firebase.signIns.get());
    }

    @Test
    void aPhoneWithoutTheAppIsToldApartFromAFailure() {
        firebase.gone.add("old-phone");
        FirebaseClient client = firebase.client();
        assertEquals(Delivery.NO_SUCH_PHONE, client.send("old-phone", NEWS));
        // 404 alone: the project is gone or wrong, and every phone would be forgotten.
        for (int status : new int[] {400, 403, 404, 429, 500, 503}) {
            firebase.answer = status;
            assertEquals(Delivery.FAILED, client.send("phone-1", NEWS), "HTTP " + status);
        }
        firebase.close();
        assertEquals(Delivery.FAILED, client.send("phone-1", NEWS));
    }

    @Test
    void withoutAUsableKeyItStaysOff() {
        for (String key : new String[] {
                null, " ", "not json", "{}", "{\"project_id\":\"a\"}",
                firebase.serviceAccount().replace("BEGIN PRIVATE KEY-----\\n", "BEGIN PRIVATE KEY-----\\nAAAA")}) {
            FirebaseClient client = new FirebaseClient(key, "http://127.0.0.1:1");
            assertFalse(client.configured());
            assertEquals(Delivery.FAILED, client.send("phone-1", NEWS));
        }
    }

    /** Some forms turn the \n of the key into line breaks, which JSON does not allow. */
    @Test
    void aKeyWithRealLineBreaksWorksToo() {
        FirebaseClient client = new FirebaseClient(
                "\n" + firebase.serviceAccount().replace("\\n", "\n") + "\n",
                firebase.serviceAccount().replaceAll(".*\"token_uri\":\"([^\"]+)/token\".*", "$1"));
        assertEquals(Delivery.SENT, client.send("phone-1", NEWS));
    }
}

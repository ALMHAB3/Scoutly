package com.scoutly.api;

import com.scoutly.api.FirebaseClient.Delivery;
import com.scoutly.api.FirebaseClient.Message;
import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

/**
 * Shows on a customer's phones what was written to the inbox, also while the
 * app is closed. Nothing here can undo or refuse what it tells about: the inbox
 * keeps every message, with or without a phone.
 */
@Component
class PhoneMessages {
    private static final Logger LOG = LoggerFactory.getLogger(PhoneMessages.class);
    private static final int WAIT_SECONDS = 5;
    /** An account has a few phones; whoever registers more does not keep the server busy. */
    private static final int PHONES = 10;

    private final JdbcTemplate jdbc;
    private volatile FirebaseClient firebase;
    private final ExecutorService senders = Executors.newFixedThreadPool(4, work -> {
        Thread thread = new Thread(work, "phone-messages");
        thread.setDaemon(true);
        return thread;
    });

    PhoneMessages(JdbcTemplate jdbc, FirebaseClient firebase) {
        this.jdbc = jdbc;
        this.firebase = firebase;
    }

    void setFirebase(FirebaseClient firebase) {
        this.firebase = firebase;
    }

    /** Whether messages can be shown on phones at all. */
    boolean areOn() {
        return firebase.configured();
    }

    /**
     * Does {@code sending} after what the request saves is saved, and never when it is undone.
     * It works outside of the request's transaction, whose role sees only the phones of its
     * own account.
     */
    void onceSaved(Runnable sending) {
        if (!areOn()) return;
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            send(sending);
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                send(sending);
            }
        });
    }

    /**
     * Waits a little for the end: a server that is paused between requests could
     * otherwise stop in the middle. What takes longer goes on without the request.
     */
    private void send(Runnable sending) {
        try {
            senders.submit(sending).get(WAIT_SECONDS, TimeUnit.SECONDS);
        } catch (TimeoutException exception) {
            LOG.info("Showing messages on phones goes on after the request");
        } catch (InterruptedException exception) {
            Thread.currentThread().interrupt();
        } catch (ExecutionException | RuntimeException exception) {
            LOG.warn("Messages could not be shown on phones: {}", exception.toString());
        }
    }

    /** Shows one message of the customer's inbox on every phone of the customer. */
    void show(long customer, String event) {
        List<Map<String, Object>> phones = jdbc.queryForList("""
                SELECT t.token, n.id, n.title_en, n.title_ar, n.body_en, n.body_ar,
                       COALESCE(s.settings ->> 'locale', 'ar') = 'en' AS english,
                """ + CustomerInbox.PAGE + """
                FROM public.user_notifications n
                JOIN public.user_push_tokens t ON t.user_id = n.user_id
                LEFT JOIN public.user_settings s ON s.user_id = n.user_id
                WHERE n.user_id = ? AND n.event_key = ?
                ORDER BY t.last_seen_at DESC
                LIMIT ?
                """, customer, event, PHONES);
        for (Map<String, Object> phone : phones) {
            String language = Boolean.TRUE.equals(phone.get("english")) ? "en" : "ar";
            // The names the app knows from the inbox.
            Map<String, String> data = new TreeMap<>();
            for (String name : List.of("id", "target_type", "offer_id")) {
                if (phone.get(name) != null) data.put(name, phone.get(name).toString());
            }
            show((String) phone.get("token"), new Message(
                    (String) phone.get("title_" + language), (String) phone.get("body_" + language),
                    event, data));
        }
    }

    /** Tells the administrators that something waits for them; they have no inbox. */
    void showAdministrators(String title, String body) {
        for (String phone : jdbc.queryForList("""
                SELECT t.token FROM public.user_push_tokens t
                JOIN public.users u ON u.id = t.user_id
                WHERE u.role = 'admin'
                """, String.class)) {
            show(phone, new Message(title, body, body, Map.of()));
        }
    }

    private void show(String phone, Message message) {
        if (firebase.send(phone, message) == Delivery.NO_SUCH_PHONE) {
            jdbc.update("DELETE FROM public.user_push_tokens WHERE token = ?", phone);
        }
    }

    @PreDestroy
    void stop() {
        senders.shutdown();
    }
}

package com.scoutly.api;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.LocalTime;
import java.time.ZoneId;

/**
 * Shows on phones what nobody writes at a certain moment: a flight that leaves
 * soon and a new offer. The app finds both when it reads the inbox; this is for
 * the customers who do not open it.
 */
@Component
class PhoneNewsJob {
    private static final Logger LOG = LoggerFactory.getLogger(PhoneNewsJob.class);
    private static final ZoneId LIBYA = ZoneId.of("Africa/Tripoli");
    /** Nobody is woken up by a reminder. */
    private static final LocalTime MORNING = LocalTime.of(9, 0);
    private static final LocalTime EVENING = LocalTime.of(21, 0);

    private final JdbcTemplate jdbc;
    private final CustomerInbox inbox;
    private final PhoneMessages phones;

    PhoneNewsJob(JdbcTemplate jdbc, CustomerInbox inbox, PhoneMessages phones) {
        this.jdbc = jdbc;
        this.inbox = inbox;
        this.phones = phones;
    }

    /** A server that stops while nobody uses the app catches up when it starts again. */
    @Scheduled(initialDelayString = "${scoutly.phone-news.initial-delay-ms:60000}",
            fixedDelayString = "${scoutly.phone-news.interval-ms:1800000}")
    public void tellWhatIsNew() {
        tellWhatIsNew(LocalTime.now(LIBYA));
    }

    void tellWhatIsNew(LocalTime now) {
        if (!phones.areOn() || now.isBefore(MORNING) || !now.isBefore(EVENING)) return;
        try {
            tellEveryone();
        } catch (DataAccessException exception) {
            LOG.warn("The news could not be read; they are tried again: {}", exception.toString());
        }
    }

    /** An administrator adds an offer, or shows it again: the customers hear of it at once. */
    void offerSaved() {
        phones.onceSaved(this::tellEveryone);
    }

    private void tellEveryone() {
        for (long customer : jdbc.queryForList("""
                SELECT u.id FROM public.users u
                WHERE u.role = 'customer' AND EXISTS (
                    SELECT 1 FROM public.user_push_tokens t WHERE t.user_id = u.id)
                """, Long.class)) {
            for (String event : inbox.addNews(customer)) phones.show(customer, event);
        }
    }
}

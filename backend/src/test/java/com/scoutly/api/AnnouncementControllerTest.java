package com.scoutly.api;

import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.server.ResponseStatusException;

import java.util.List;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

class AnnouncementControllerTest {
    @Test
    void rejectsWhatCannotBeShown() {
        for (Map<String, Object> body : List.<Map<String, Object>>of(
                Map.of("title", "  "),
                Map.of("title", "A", "target", "admin"),
                Map.of("title", "A", "target", "url"),
                Map.of("title", "A", "target", "url", "link_url", "javascript:alert(1)"),
                Map.of("title", "A", "image_url", "http://example.com/a.jpg"),
                Map.of("title", "A", "image_url", "/api/announcements/images/../../admin"),
                Map.of("title", "A", "starts_on", "2027-01-02", "ends_on", "2027-01-01"),
                Map.of("title", "A", "starts_on", "01/02"),
                Map.of("title", "x".repeat(121)))) {
            ResponseStatusException error = assertThrows(ResponseStatusException.class,
                    () -> AnnouncementController.Announcement.from(body), body.toString());
            assertEquals(422, error.getStatusCode().value());
        }
    }

    @Test
    void withoutTheMigrationTheBoardIsEmptyAndTheAdminIsTold() {
        JdbcTemplate jdbc = mock(JdbcTemplate.class);
        when(jdbc.queryForObject(anyString(), eq(Boolean.class))).thenReturn(false);
        AnnouncementController controller = new AnnouncementController(jdbc);
        assertEquals(Map.of("announcements", List.of()), controller.current());
        assertEquals("ANNOUNCEMENTS_NOT_INSTALLED",
                assertThrows(ResponseStatusException.class, controller::all).getReason());
    }

    @Test
    void retainsTheSelectedOfferOnlyForOfferAnnouncements() {
        AnnouncementController.Announcement linked =
                AnnouncementController.Announcement.from(Map.of(
                        "title", "Tripoli week",
                        "target", "offer",
                        "offer_id", "tripoli-week"));
        assertEquals("tripoli-week", linked.offerId());

        AnnouncementController.Announcement otherTarget =
                AnnouncementController.Announcement.from(Map.of(
                        "title", "Tripoli week",
                        "target", "hotels",
                        "offer_id", "tripoli-week"));
        org.junit.jupiter.api.Assertions.assertNull(otherTarget.offerId());
    }
}

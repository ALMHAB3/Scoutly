package com.scoutly.api;

import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import java.util.Map;

import jakarta.servlet.http.HttpServletRequest;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.server.ResponseStatusException;

class OfferBookingRequestControllerTest {
    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final OfferBookingRequestController controller =
            new OfferBookingRequestController(jdbc);

    @Test
    void requestCannotBeCreatedWithoutAnAuthenticatedUser() {
        HttpServletRequest request = mock(HttpServletRequest.class);

        assertThatThrownBy(() -> controller.create(Map.of(), request))
                .isInstanceOfSatisfying(
                        ResponseStatusException.class,
                        error -> org.assertj.core.api.Assertions.assertThat(error.getStatusCode())
                                .isEqualTo(HttpStatus.UNAUTHORIZED));
        verifyNoInteractions(jdbc);
    }

    @Test
    void invalidTravelerCountIsRejectedBeforeDatabaseAccess() {
        HttpServletRequest request = mock(HttpServletRequest.class);
        when(request.getAttribute("authUserId")).thenReturn(41L);
        Map<String, Object> body = Map.of(
                "offer_id", "tripoli-week",
                "preferred_travel_date", "2027-02-01",
                "travelers", 0);

        assertThatThrownBy(() -> controller.create(body, request))
                .isInstanceOfSatisfying(
                        ResponseStatusException.class,
                        error -> org.assertj.core.api.Assertions.assertThat(error.getStatusCode())
                                .isEqualTo(HttpStatus.BAD_REQUEST));
        verifyNoInteractions(jdbc);
    }
}

package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.LocalDate;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.web.server.ResponseStatusException;

class VisaControllerTest {
    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private static final PassportDataEncryptionService ENCRYPTION =
            new PassportDataEncryptionService(PassportDataEncryptionServiceTest.newKey(3072), "");
    private final VisaController controller =
            new VisaController(
                    jdbc, ENCRYPTION, "Test SIM plan", new VisaDocumentStorage("target/uploads"),
                    new CustomerInbox(jdbc, mock(PhoneMessages.class)));

    private static MockHttpServletRequest user(long id) {
        MockHttpServletRequest request = new MockHttpServletRequest();
        request.setAttribute("authUserId", id);
        return request;
    }

    private static Map<String, Object> validBody() {
        LocalDate arrival = LocalDate.now().plusDays(20);
        Map<String, Object> body = new HashMap<>();
        body.put("full_name", "Maria Rossi");
        body.put("nationality", "Italy");
        body.put("date_of_birth", "1990-04-12");
        body.put("passport_number", "ya 1234567");
        body.put("passport_expiry", arrival.plusYears(3).toString());
        body.put("email", "maria@example.com");
        body.put("phone", "+39 333 123 4567");
        body.put("arrival_date", arrival.toString());
        body.put("stay_days", 14);
        body.put("purpose", "tourism");
        return body;
    }

    @Test
    void customerSubmitsAPendingApplication() {
        when(jdbc.queryForObject(contains("submitted_to_ministry"), eq(Integer.class), eq(7L)))
                .thenReturn(0);
        when(jdbc.queryForMap(contains("INSERT INTO public.visa_applications"), any(Object[].class)))
                .thenReturn(Map.of("id", 3L, "reference", "LYV-ABCDEFGH", "status", "pending",
                        "stay_days", 14));

        var response = controller.apply(validBody(), user(7));

        assertEquals(201, response.getStatusCode().value());
        ArgumentCaptor<Object[]> args = ArgumentCaptor.forClass(Object[].class);
        verify(jdbc).queryForMap(contains("INSERT INTO public.visa_applications"), args.capture());
        Object[] values = args.getValue();
        assertEquals(7L, values[0]);
        assertTrue(values[1].toString().matches("LYV-[A-Z2-9]{8}"));
        String sealed = new String(ENCRYPTION.open(7, VisaController.DETAILS,
                new PassportDataEncryptionService.Sealed((String) values[2], (byte[]) values[3])),
                java.nio.charset.StandardCharsets.UTF_8);
        assertTrue(sealed.contains("\"YA1234567\""), sealed); // passport normalized
        assertEquals(14, values[8]);
        assertEquals("tourism", values[9]);
    }

    @Test
    void rejectsLibyanCitizensShortPassportsAndLongStays() {
        Map<String, Object> libyan = validBody();
        libyan.put("nationality", "Libya");
        assertThrows(ResponseStatusException.class, () -> controller.apply(libyan, user(7)));

        Map<String, Object> passport = validBody();
        passport.put("passport_expiry", LocalDate.now().plusMonths(2).toString());
        ResponseStatusException expiry = assertThrows(ResponseStatusException.class,
                () -> controller.apply(passport, user(7)));
        assertTrue(expiry.getReason().contains("6 months"));

        Map<String, Object> stay = validBody();
        stay.put("stay_days", 366);
        assertThrows(ResponseStatusException.class, () -> controller.apply(stay, user(7)));
        verify(jdbc, never()).queryForMap(contains("INSERT"), any(Object[].class));
    }

    @Test
    void onlyOneApplicationCanBeUnderReview() {
        when(jdbc.queryForObject(contains("submitted_to_ministry"), eq(Integer.class), eq(7L)))
                .thenReturn(1);
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.apply(validBody(), user(7)));
        assertEquals(409, error.getStatusCode().value());
    }

    @Test
    void adminCanSubmitToMinistryAndThenUploadOfficialApproval() {
        when(jdbc.queryForObject(contains("SELECT role FROM users"), eq(String.class), eq(1L)))
                .thenReturn("admin");
        LocalDate arrival = LocalDate.now().plusDays(10);
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(3L)))
                .thenReturn(List.of(Map.of("id", 3L, "status", "pending",
                        "arrival_date", java.sql.Date.valueOf(arrival), "stay_days", 14)));
        when(jdbc.queryForMap(contains("SET status = 'submitted_to_ministry'"), any(Object[].class)))
                .thenReturn(Map.of("id", 3L, "status", "submitted_to_ministry",
                        "ministry_reference", "MOFA-2026-991", "stay_days", 14));

        var submitted = controller.submitToMinistry(
                3L, Map.of("ministry_reference", "MOFA-2026-991"), user(1));
        assertEquals("submitted_to_ministry",
                ((Map<?, ?>) submitted.get("application")).get("status"));

        when(jdbc.queryForList(contains("FOR UPDATE"), eq(3L)))
                .thenReturn(List.of(Map.of("id", 3L, "status", "submitted_to_ministry",
                        "arrival_date", java.sql.Date.valueOf(arrival), "stay_days", 14)));
        when(jdbc.queryForMap(contains("SET status = 'approved'"), any(Object[].class)))
                .thenReturn(Map.of("id", 3L, "status", "approved",
                        "visa_number", "MOI-2026-7788", "stay_days", 14));

        var approved = controller.approveWithDocument(3L, null, "MOI-2026-7788", null, user(1));
        assertEquals("approved", ((Map<?, ?>) approved.get("application")).get("status"));

        ArgumentCaptor<Object[]> args = ArgumentCaptor.forClass(Object[].class);
        verify(jdbc).queryForMap(contains("SET status = 'approved'"), args.capture());
        assertEquals("MOI-2026-7788", args.getValue()[0]);
    }

    @Test
    void approvalIssuesVisaNumberValidityAndSimCode() {
        when(jdbc.queryForObject(contains("SELECT role FROM users"), eq(String.class), eq(1L)))
                .thenReturn("admin");
        LocalDate arrival = LocalDate.now().plusDays(10);
        when(jdbc.queryForList(contains("FOR UPDATE"), eq(3L)))
                .thenReturn(List.of(Map.of("id", 3L, "status", "submitted_to_ministry",
                        "arrival_date", java.sql.Date.valueOf(arrival), "stay_days", 14)));
        when(jdbc.queryForMap(contains("SET status = 'approved'"), any(Object[].class)))
                .thenReturn(Map.of("id", 3L, "status", "approved", "stay_days", 14));

        controller.approve(3L, user(1));

        ArgumentCaptor<Object[]> args = ArgumentCaptor.forClass(Object[].class);
        verify(jdbc).queryForMap(contains("SET status = 'approved'"), args.capture());
        Object[] values = args.getValue();
        assertTrue(values[0].toString().matches("LY-EV-\\d{4}-[A-Z2-9]{6}"));
        assertEquals(arrival, values[1]);
        assertEquals(arrival.plusDays(14), values[2]);
        assertTrue(values[3].toString().matches("SIM-[A-Z2-9]{4}(-[A-Z2-9]{4}){3}"));
        assertEquals("Test SIM plan", values[4]);
        assertEquals(1L, values[9]);
    }

    @Test
    void customersCannotReviewAndReviewedApplicationsStayFinal() {
        when(jdbc.queryForObject(contains("SELECT role FROM users"), eq(String.class), eq(7L)))
                .thenReturn("customer");
        ResponseStatusException forbidden = assertThrows(ResponseStatusException.class,
                () -> controller.approve(3L, user(7)));
        assertEquals(403, forbidden.getStatusCode().value());

        when(jdbc.queryForObject(contains("SELECT role FROM users"), eq(String.class), eq(1L)))
                .thenReturn("admin");
        when(jdbc.queryForList(contains("FOR UPDATE"), anyLong()))
                .thenReturn(List.of(Map.of("id", 3L, "status", "approved")));
        ResponseStatusException conflict = assertThrows(ResponseStatusException.class,
                () -> controller.reject(3L, Map.of("note", "x"), user(1)));
        assertEquals(409, conflict.getStatusCode().value());
        verify(jdbc, never()).queryForMap(contains("SET status = 'rejected'"), any(Object[].class));
    }

    @Test
    void missingMigrationIsReported() {
        when(jdbc.queryForObject(contains("to_regclass"), eq(Boolean.class))).thenReturn(false);
        ResponseStatusException error = assertThrows(ResponseStatusException.class,
                () -> controller.myApplications(user(7)));
        assertEquals(503, error.getStatusCode().value());
        assertEquals(VisaController.MIGRATION_REQUIRED, error.getReason());
        verify(jdbc, never()).queryForList(anyString(), any(Object[].class));
    }
}

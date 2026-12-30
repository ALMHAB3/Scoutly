package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.web.server.ResponseStatusException;

class EmailCodeServiceTest {
    private static final String EMAIL = "user@example.com";
    private static final String SECRET = "a-test-only-secret-with-at-least-32-characters";

    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final JavaMailSender mailSender = mock(JavaMailSender.class);
    private final EmailCodeService service =
            new EmailCodeService(jdbc, mailSender, true, "smtp.example.com", "no-reply@example.com", SECRET);

    @Test
    void resetRequestSendsCodeAndPasswordCanBeChangedOnlyOnce() {
        when(jdbc.queryForObject(contains("password_reset_codes"), eq(Integer.class), eq(EMAIL)))
                .thenReturn(0);
        when(jdbc.queryForObject(contains("FROM users WHERE LOWER(email)"), eq(Integer.class), eq(EMAIL)))
                .thenReturn(1);

        service.requestCode(EMAIL);

        ArgumentCaptor<SimpleMailMessage> messageCaptor = ArgumentCaptor.forClass(SimpleMailMessage.class);
        verify(mailSender).send(messageCaptor.capture());
        assertEquals(EMAIL, messageCaptor.getValue().getTo()[0]);
        Matcher codeMatcher = Pattern.compile("\\b(\\d{6})\\b")
                .matcher(messageCaptor.getValue().getText());
        assertTrue(codeMatcher.find());
        String code = codeMatcher.group(1);
        String text = messageCaptor.getValue().getText();
        assertTrue(text.contains("رمز استعادة كلمة المرور هو " + code));
        assertTrue(text.contains("Your password reset code is " + code));
        assertTrue(messageCaptor.getValue().getSubject().contains("Scoutly"));

        ArgumentCaptor<String> hashCaptor = ArgumentCaptor.forClass(String.class);
        verify(jdbc).update(
                contains("INSERT INTO password_reset_codes"),
                eq(EMAIL),
                hashCaptor.capture(),
                any(Timestamp.class),
                any(Timestamp.class));

        Map<String, Object> resetRow = new HashMap<>();
        resetRow.put("code_hash", hashCaptor.getValue());
        resetRow.put("expires_at", Timestamp.from(Instant.now().plusSeconds(300)));
        resetRow.put("attempts", 0);
        when(jdbc.queryForList(contains("SELECT code_hash"), eq(EMAIL)))
                .thenReturn(List.of(resetRow));
        when(jdbc.queryForObject(contains("SELECT id FROM users"), eq(Long.class), eq(EMAIL)))
                .thenReturn(1L);
        when(jdbc.update(contains("UPDATE users SET password"), anyString(), eq(1L)))
                .thenReturn(1);

        assertTrue(service.resetPassword(EMAIL, code, "new-password"));
        ArgumentCaptor<String> passwordCaptor = ArgumentCaptor.forClass(String.class);
        verify(jdbc).update(
                contains("UPDATE users SET password"),
                passwordCaptor.capture(),
                eq(1L));
        assertNotEquals("new-password", passwordCaptor.getValue());
        assertTrue(new BCryptPasswordEncoder().matches("new-password", passwordCaptor.getValue()));
        verify(jdbc).update(contains("DELETE FROM api_tokens"), eq(1L));
        verify(jdbc).update("DELETE FROM password_reset_codes WHERE email = ?", EMAIL);
    }

    /** Stores what the service saves, like the table does. */
    private Map<String, Object> savedCode() {
        ArgumentCaptor<String> hash = ArgumentCaptor.forClass(String.class);
        verify(jdbc).update(contains("INSERT INTO password_reset_codes"), eq(EMAIL),
                hash.capture(), any(Timestamp.class), any(Timestamp.class));
        Map<String, Object> row = new HashMap<>();
        row.put("code_hash", hash.getValue());
        row.put("expires_at", Timestamp.from(Instant.now().plusSeconds(300)));
        row.put("attempts", 0);
        when(jdbc.queryForList(contains("SELECT code_hash"), eq(EMAIL))).thenReturn(List.of(row));
        return row;
    }

    private String mailedCode() {
        ArgumentCaptor<SimpleMailMessage> message = ArgumentCaptor.forClass(SimpleMailMessage.class);
        verify(mailSender).send(message.capture());
        Matcher code = Pattern.compile("\\b(\\d{6})\\b").matcher(message.getValue().getText());
        assertTrue(code.find());
        return code.group(1);
    }

    private void accountsWithThisEmail(int count) {
        when(jdbc.queryForObject(contains("FROM users WHERE LOWER(email)"), eq(Integer.class), eq(EMAIL)))
                .thenReturn(count);
    }

    @Test
    void aNewAddressGetsACodeThatOpensOneAccount() {
        accountsWithThisEmail(0);

        assertTrue(service.requestSignUpCode(" User@Example.com "));

        ArgumentCaptor<SimpleMailMessage> message = ArgumentCaptor.forClass(SimpleMailMessage.class);
        verify(mailSender).send(message.capture());
        String code = mailedCode();
        assertEquals(EMAIL, message.getValue().getTo()[0]);
        assertEquals("no-reply@example.com", message.getValue().getFrom());
        assertTrue(message.getValue().getText().contains("رمز تأكيد بريدك الإلكتروني هو " + code));
        assertTrue(message.getValue().getText().contains("Your email confirmation code is " + code));

        savedCode();
        String wrong = code.equals("000000") ? "000001" : "000000";
        assertFalse(service.useSignUpCode(EMAIL, wrong));
        verify(jdbc).update("UPDATE password_reset_codes SET attempts = attempts + 1 WHERE email = ?", EMAIL);
        verify(jdbc, never()).update("DELETE FROM password_reset_codes WHERE email = ?", EMAIL);
        assertTrue(service.useSignUpCode("USER@example.com", code));
        verify(jdbc).update("DELETE FROM password_reset_codes WHERE email = ?", EMAIL);
    }

    @Test
    void anAddressWithAnAccountGetsNoSignUpCode() {
        accountsWithThisEmail(1);

        assertFalse(service.requestSignUpCode(EMAIL));

        verify(mailSender, never()).send(any(SimpleMailMessage.class));
    }

    @Test
    void aCodeWorksOnlyForWhatItWasSentFor() {
        accountsWithThisEmail(0);
        service.requestSignUpCode(EMAIL);
        savedCode();

        assertFalse(service.verifyCode(EMAIL, mailedCode()));
        assertFalse(service.resetPassword(EMAIL, mailedCode(), "new-password"));
    }

    @Test
    void askingAgainWithinAMinuteKeepsTheFirstSignUpCode() {
        accountsWithThisEmail(0);
        when(jdbc.queryForObject(contains("password_reset_codes"), eq(Integer.class), eq(EMAIL),
                any(Timestamp.class))).thenReturn(1);

        assertTrue(service.requestSignUpCode(EMAIL));

        verify(mailSender, never()).send(any(SimpleMailMessage.class));
        verify(jdbc, never()).update(contains("INSERT INTO password_reset_codes"), any(Object[].class));
    }

    @Test
    void signUpSaysWhenAnAddressAskedForTooManyCodes() {
        accountsWithThisEmail(0);
        for (int i = 0; i < EmailCodeService.DAILY_CODE_LIMIT; i++) service.requestSignUpCode(EMAIL);

        ResponseStatusException exception =
                assertThrows(ResponseStatusException.class, () -> service.requestSignUpCode(EMAIL));

        assertEquals(HttpStatus.TOO_MANY_REQUESTS, exception.getStatusCode());
    }

    @Test
    void aMessageThatIsNotAcceptedIsReported() {
        accountsWithThisEmail(0);
        org.mockito.Mockito.doThrow(new org.springframework.mail.MailSendException("refused"))
                .when(mailSender).send(any(SimpleMailMessage.class));

        ResponseStatusException exception =
                assertThrows(ResponseStatusException.class, () -> service.requestSignUpCode(EMAIL));

        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, exception.getStatusCode());
        assertEquals("EMAIL_NOT_SENT", exception.getReason());
    }

    @Test
    void someoneElsesWrongGuessesDoNotBlockTheOwnerFromANewCode() {
        Map<String, Object> row = new HashMap<>();
        row.put("code_hash", "0".repeat(64));
        row.put("expires_at", Timestamp.from(Instant.now().plusSeconds(300)));
        row.put("attempts", 4);
        when(jdbc.queryForList(contains("SELECT code_hash"), eq(EMAIL))).thenReturn(List.of(row));

        assertFalse(service.verifyCode(EMAIL, "123456"));
        verify(jdbc).update("UPDATE password_reset_codes SET attempts = attempts + 1 WHERE email = ?", EMAIL);

        // After the resend interval the owner gets a new code with fresh guesses.
        when(jdbc.queryForObject(contains("FROM users WHERE LOWER(email)"), eq(Integer.class), eq(EMAIL)))
                .thenReturn(1);
        service.requestCode(EMAIL);

        verify(mailSender).send(any(SimpleMailMessage.class));
        verify(jdbc).update(contains("attempts = 0"), any(Object[].class));
    }

    @Test
    void codesPerEmailAreCappedPerDay() {
        when(jdbc.queryForObject(contains("FROM users WHERE LOWER(email)"), eq(Integer.class), eq(EMAIL)))
                .thenReturn(1);
        for (int i = 0; i < EmailCodeService.DAILY_CODE_LIMIT + 3; i++) {
            service.requestCode(EMAIL);
        }
        verify(mailSender, times(EmailCodeService.DAILY_CODE_LIMIT))
                .send(any(SimpleMailMessage.class));
    }

    @Test
    void unknownEmailDoesNotSendEmail() {
        when(jdbc.queryForObject(contains("password_reset_codes"), eq(Integer.class), eq(EMAIL)))
                .thenReturn(0);
        when(jdbc.queryForObject(contains("FROM users WHERE LOWER(email)"), eq(Integer.class), eq(EMAIL)))
                .thenReturn(0);

        service.requestCode(EMAIL);

        verify(mailSender, never()).send(any(SimpleMailMessage.class));
    }

    @Test
    void nothingIsPromisedWhenMailIsNotConfigured() {
        EmailCodeService disabled =
                new EmailCodeService(jdbc, mailSender, false, "smtp.example.com",
                        "no-reply@example.com", SECRET);

        ResponseStatusException exception =
                assertThrows(ResponseStatusException.class, () -> disabled.requestCode(EMAIL));

        assertEquals(HttpStatus.SERVICE_UNAVAILABLE, exception.getStatusCode());
        assertEquals("EMAIL_NOT_CONFIGURED", exception.getReason());
        assertEquals("EMAIL_NOT_CONFIGURED", assertThrows(ResponseStatusException.class,
                () -> disabled.requestSignUpCode(EMAIL)).getReason());
    }

    @Test
    void malformedCodeIsRejectedWithoutDatabaseLookup() {
        assertFalse(service.verifyCode(EMAIL, "12x"));
        verify(jdbc, never()).queryForList(anyString(), any(Object[].class));
    }
}

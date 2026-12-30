package com.scoutly.api;

import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.SecureRandom;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

/**
 * One-time codes sent by email: to confirm the address of a new account, and
 * to choose a new password for an existing one.
 *
 * Both kinds share the table password_reset_codes, one code per address: a
 * sign-up code goes only to an address without an account and a reset code
 * only to one with an account. What a code was sent for is part of its hash,
 * so it never works for the other.
 */
@Service
public class EmailCodeService {
    private static final org.slf4j.Logger LOG =
            org.slf4j.LoggerFactory.getLogger(EmailCodeService.class);
    private static final int CODE_ATTEMPT_LIMIT = 5;
    private static final long CODE_LIFETIME_SECONDS = 10 * 60;
    private static final long RESEND_INTERVAL_SECONDS = 60;
    /**
     * Each code allows CODE_ATTEMPT_LIMIT guesses. Anyone can make those
     * guesses, so using them up must not lock the mailbox owner out: a new code
     * (with fresh guesses) can be requested after the resend interval. Total
     * guesses per email are bounded by this daily issuance cap instead, and the
     * API also limits wrong guesses per client.
     */
    static final int DAILY_CODE_LIMIT = 30;
    private static final long ISSUANCE_WINDOW_SECONDS = 24 * 60 * 60;
    private static final int MAX_TRACKED_EMAILS = 50_000;
    private final Map<String, java.util.ArrayDeque<Instant>> issued = new java.util.HashMap<>();

    /** What a code is for, and its message; the app's language is not known here, so it carries both. */
    private enum Purpose {
        PASSWORD_RESET("",
                "رمز استعادة كلمة المرور في Scoutly | Your Scoutly password reset code",
                "رمز استعادة كلمة المرور هو ", "Your password reset code is "),
        SIGN_UP("sign-up:",
                "رمز تأكيد بريدك في Scoutly | Your Scoutly confirmation code",
                "رمز تأكيد بريدك الإلكتروني هو ", "Your email confirmation code is ");

        final String hashPrefix;
        final String subject;
        final String arabic;
        final String english;

        Purpose(String hashPrefix, String subject, String arabic, String english) {
            this.hashPrefix = hashPrefix;
            this.subject = subject;
            this.arabic = arabic;
            this.english = english;
        }
    }

    private final JdbcTemplate jdbc;
    private final JavaMailSender mailSender;
    private final PasswordEncoder passwords = new BCryptPasswordEncoder();
    private final SecureRandom random = new SecureRandom();
    private final boolean mailEnabled;
    private final String mailHost;
    private final String mailFrom;
    private final String hmacSecret;

    /** Database-backed limits; absent in unit tests, then memory alone applies. */
    private SharedRateLimiter sharedLimits;

    @org.springframework.beans.factory.annotation.Autowired(required = false)
    void setSharedRateLimiter(SharedRateLimiter sharedLimits) {
        this.sharedLimits = sharedLimits;
    }

    public EmailCodeService(
            JdbcTemplate jdbc,
            JavaMailSender mailSender,
            @Value("${app.mail.enabled:false}") boolean mailEnabled,
            @Value("${spring.mail.host:}") String mailHost,
            @Value("${app.mail.from:}") String mailFrom,
            @Value("${app.password-reset.hmac-secret:}") String hmacSecret) {
        this.jdbc = jdbc;
        this.mailSender = mailSender;
        this.mailEnabled = mailEnabled;
        this.mailHost = mailHost;
        this.mailFrom = mailFrom;
        this.hmacSecret = hmacSecret;
        if (!canSend()) {
            LOG.warn("Email codes cannot be sent, so nobody can sign up or reset a password. Set "
                    + "MAIL_ENABLED=true, SMTP_HOST, MAIL_FROM and a PASSWORD_RESET_HMAC_SECRET "
                    + "of at least 32 characters.");
        }
    }

    /** Sends a reset code when the address has an account; the caller is not told whether it does. */
    @Transactional
    public void requestCode(String email) {
        requireDeliveryConfiguration();
        String normalizedEmail = normalizeEmail(email);
        setLocalRlsSetting("app.auth_email", normalizedEmail);
        if (isRecentlyRequested(normalizedEmail) || !hasAccount(normalizedEmail)) return;
        sendCode(Purpose.PASSWORD_RESET, normalizedEmail);
    }

    /**
     * Sends the code that confirms the address of a new account, or answers
     * false when the address already has one. Asking again within the resend
     * interval sends nothing: the code sent before still works.
     */
    @Transactional
    public boolean requestSignUpCode(String email) {
        requireDeliveryConfiguration();
        String normalizedEmail = normalizeEmail(email);
        setLocalRlsSetting("app.auth_email", normalizedEmail);
        if (hasAccount(normalizedEmail)) return false;
        if (isRecentlyRequested(normalizedEmail)) return true;
        if (!sendCode(Purpose.SIGN_UP, normalizedEmail)) {
            throw new ResponseStatusException(HttpStatus.TOO_MANY_REQUESTS,
                    "Too many codes were requested for this email; try again tomorrow.");
        }
        return true;
    }

    /** Stores and mails a new code, unless the address already got its share for today. */
    private boolean sendCode(Purpose purpose, String email) {
        Instant now = Instant.now();
        if (!reserveIssuance(email, now)) return false;
        if (sharedLimits != null && !sharedLimits.tryAcquire("reset-code", email,
                java.time.Duration.ofSeconds(ISSUANCE_WINDOW_SECONDS), DAILY_CODE_LIMIT)) {
            return false;
        }
        String code = String.format(Locale.ROOT, "%06d", random.nextInt(1_000_000));
        jdbc.update("""
                INSERT INTO password_reset_codes (email, code_hash, created_at, expires_at, attempts)
                VALUES (?, ?, ?, ?, 0)
                ON CONFLICT (email) DO UPDATE SET
                    code_hash = EXCLUDED.code_hash,
                    created_at = EXCLUDED.created_at,
                    expires_at = EXCLUDED.expires_at,
                    attempts = 0
                """,
                email,
                hashCode(purpose, email, code),
                Timestamp.from(now),
                Timestamp.from(now.plusSeconds(CODE_LIFETIME_SECONDS)));

        try {
            SimpleMailMessage message = new SimpleMailMessage();
            message.setFrom(mailFrom);
            message.setTo(email);
            message.setSubject(purpose.subject);
            message.setText(purpose.arabic + code
                    + ". تنتهي صلاحيته خلال 10 دقائق. إذا لم تطلب هذا الرمز فتجاهل هذه الرسالة."
                    + "\n\n"
                    + purpose.english + code
                    + ". It expires in 10 minutes. If you did not request this, ignore this email.");
            mailSender.send(message);
        } catch (RuntimeException exception) {
            // The cause can name the address, so only its type is logged.
            LOG.error("Email code could not be sent: {}", exception.getClass().getSimpleName());
            throw new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE, "EMAIL_NOT_SENT");
        }
        return true;
    }

    /** Whether this is the reset code of the address; a wrong one counts as a guess. */
    @Transactional
    public boolean verifyCode(String email, String code) {
        return isCurrentCode(Purpose.PASSWORD_RESET, email, code);
    }

    /**
     * Uses up the sign-up code of the address, or answers false when it is not
     * that code. Opening the account belongs in the same transaction, so that
     * the code still works if that fails.
     */
    @Transactional
    public boolean useSignUpCode(String email, String code) {
        if (!isCurrentCode(Purpose.SIGN_UP, email, code)) return false;
        deleteCode(normalizeEmail(email));
        return true;
    }

    private boolean isCurrentCode(Purpose purpose, String email, String code) {
        String normalizedEmail = normalizeEmail(email);
        setLocalRlsSetting("app.auth_email", normalizedEmail);
        if (!isValidCode(code)) return false;

        List<Map<String, Object>> rows = jdbc.queryForList(
                "SELECT code_hash, expires_at, attempts FROM password_reset_codes WHERE email = ? FOR UPDATE",
                normalizedEmail);
        if (rows.isEmpty()) return false;

        Map<String, Object> row = rows.getFirst();
        Timestamp expiresAt = (Timestamp) row.get("expires_at");
        int attempts = ((Number) row.get("attempts")).intValue();
        // Expired or used-up codes are left in place: the row is what keeps
        // the resend cooldown in force.
        if (expiresAt.toInstant().isBefore(Instant.now()) || attempts >= CODE_ATTEMPT_LIMIT) {
            return false;
        }

        String expectedHash = (String) row.get("code_hash");
        if (!java.security.MessageDigest.isEqual(
                expectedHash.getBytes(StandardCharsets.US_ASCII),
                hashCode(purpose, normalizedEmail, code).getBytes(StandardCharsets.US_ASCII))) {
            jdbc.update("UPDATE password_reset_codes SET attempts = attempts + 1 WHERE email = ?",
                    normalizedEmail);
            return false;
        }
        return true;
    }

    @Transactional
    public boolean resetPassword(String email, String code, String newPassword) {
        String normalizedEmail = normalizeEmail(email);
        if (newPassword.length() < 8 || !verifyCode(normalizedEmail, code)) return false;

        Long userId = jdbc.queryForObject(
                // Older accounts can hold capital letters; sign-in prefers the exact address.
                "SELECT id FROM users WHERE LOWER(email) = ? "
                        + "ORDER BY (email = LOWER(email)) DESC, id LIMIT 1",
                Long.class, normalizedEmail);
        if (userId == null) {
            deleteCode(normalizedEmail);
            return false;
        }
        setLocalRlsSetting("app.user_id", Long.toString(userId));
        setLocalRlsSetting("app.auth_role", "password_reset");

        int updated = jdbc.update("UPDATE users SET password = ?, updated_at = NOW() WHERE id = ?",
                passwords.encode(newPassword), userId);
        if (updated != 1) {
            deleteCode(normalizedEmail);
            return false;
        }
        jdbc.update("DELETE FROM api_tokens WHERE user_id = ?", userId);
        new SessionTokenService(jdbc).revokeRefreshTokens(userId);
        deleteCode(normalizedEmail);
        return true;
    }

    private boolean hasAccount(String email) {
        Integer count = jdbc.queryForObject(
                "SELECT COUNT(*) FROM users WHERE LOWER(email) = ?", Integer.class, email);
        return count != null && count > 0;
    }

    private boolean isRecentlyRequested(String email) {
        Integer count = jdbc.queryForObject("""
                SELECT COUNT(*) FROM password_reset_codes
                WHERE email = ? AND created_at > ?
                """,
                Integer.class,
                email,
                Timestamp.from(Instant.now().minusSeconds(RESEND_INTERVAL_SECONDS)));
        return count != null && count > 0;
    }

    private synchronized boolean reserveIssuance(String email, Instant now) {
        if (issued.size() > MAX_TRACKED_EMAILS) issued.clear();
        java.util.ArrayDeque<Instant> times =
                issued.computeIfAbsent(email, key -> new java.util.ArrayDeque<>());
        Instant windowStart = now.minusSeconds(ISSUANCE_WINDOW_SECONDS);
        while (!times.isEmpty() && times.peekFirst().isBefore(windowStart)) times.pollFirst();
        if (times.size() >= DAILY_CODE_LIMIT) return false;
        times.addLast(now);
        return true;
    }

    private void deleteCode(String email) {
        jdbc.update("DELETE FROM password_reset_codes WHERE email = ?", email);
    }

    private void setLocalRlsSetting(String name, String value) {
        jdbc.queryForObject("SELECT set_config(?, ?, TRUE)", String.class, name, value);
    }

    private boolean canSend() {
        return mailEnabled && mailSender != null && !mailHost.isBlank()
                && !mailFrom.isBlank() && hmacSecret.length() >= 32;
    }

    private void requireDeliveryConfiguration() {
        if (!canSend()) {
            throw new ResponseStatusException(
                    HttpStatus.SERVICE_UNAVAILABLE, "EMAIL_NOT_CONFIGURED");
        }
    }

    private static String normalizeEmail(String email) {
        return email == null ? "" : email.trim().toLowerCase(Locale.ROOT);
    }

    private static boolean isValidCode(String code) {
        return code != null && code.matches("\\d{6}");
    }

    private String hashCode(Purpose purpose, String email, String code) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(hmacSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            return HexFormat.of().formatHex(
                    mac.doFinal((purpose.hashPrefix + email + ":" + code).getBytes(StandardCharsets.UTF_8)));
        } catch (GeneralSecurityException exception) {
            throw new IllegalStateException("Unable to hash an email code", exception);
        }
    }
}

package com.scoutly.api;

import java.security.SecureRandom;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * Issues and rotates app session tokens.
 *
 * With migration 20261223_refresh_tokens installed, a sign-in returns a
 * one-hour access token and a 60-day refresh token. Each refresh token can
 * be traded once for a new pair (rotation); presenting it again over a
 * minute later revokes its whole session, because only a copy could still
 * hold it. Without the migration, or for an app version that cannot
 * refresh, a sign-in returns a 30-day access token alone, as before. Only SHA-256 hashes of tokens are stored.
 */
public class SessionTokenService {
    private static final Logger LOG = LoggerFactory.getLogger(SessionTokenService.class);
    static final Duration ACCESS_TTL = Duration.ofHours(1);
    static final Duration LEGACY_ACCESS_TTL = Duration.ofDays(30);
    static final Duration REFRESH_TTL = Duration.ofDays(60);

    private final JdbcTemplate jdbc;
    private final SecureRandom random = new SecureRandom();
    private volatile boolean refreshSchemaFound;

    public SessionTokenService(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** What a sign-in or a refresh gives the app. */
    public record Issued(String accessToken, Duration accessTtl, String refreshToken) {
        Map<String, Object> toMap() {
            Map<String, Object> map = new LinkedHashMap<>();
            map.put("token", accessToken);
            map.put("expires_in", accessTtl.toSeconds());
            if (refreshToken != null) map.put("refresh_token", refreshToken);
            return map;
        }
    }

    /** Outcome of a refresh: new tokens, or the reason there are none. */
    public record Refreshed(Issued issued, long userId, String failure) {}

    /**
     * Starts a new session for a user who has just proven who they are.
     * appCanRefresh is false for app versions older than refresh tokens.
     */
    public Issued issue(long userId, boolean appCanRefresh) {
        if (!appCanRefresh || !refreshSchema()) {
            String access = newToken();
            insertAccess(userId, access, LEGACY_ACCESS_TTL, null);
            return new Issued(access, LEGACY_ACCESS_TTL, null);
        }
        return issueInFamily(userId, UUID.randomUUID());
    }

    /**
     * Trades a refresh token for a new pair, in one database step. A refresh
     * token that was already used revokes its whole session.
     */
    public Refreshed refresh(String refreshToken) {
        if (!refreshSchema()) return new Refreshed(null, 0, "REFRESH_UNAVAILABLE");
        if (refreshToken == null || !refreshToken.matches("[0-9a-f]{64}")) {
            return new Refreshed(null, 0, "INVALID_REFRESH_TOKEN");
        }
        String access = newToken();
        String refresh = newToken();
        Instant now = Instant.now();
        Map<String, Object> row = jdbc.queryForMap("""
                SELECT user_id, outcome
                FROM public.zentrip_rotate_refresh_token(?, ?, ?, ?, ?)
                """, TokenAuthFilter.sha256(refreshToken), TokenAuthFilter.sha256(refresh),
                TokenAuthFilter.sha256(access), Timestamp.from(now.plus(ACCESS_TTL)),
                Timestamp.from(now.plus(REFRESH_TTL)));
        long userId = row.get("user_id") instanceof Number number ? number.longValue() : 0;
        String outcome = String.valueOf(row.get("outcome"));
        if (!"ok".equals(outcome)) {
            if ("reused".equals(outcome)) {
                LOG.warn("A used refresh token was presented again; its session was revoked");
            }
            return new Refreshed(null, userId, "INVALID_REFRESH_TOKEN");
        }
        return new Refreshed(new Issued(access, ACCESS_TTL, refresh), userId, null);
    }

    /** Ends the session the given access token belongs to (sign-out). */
    public void revokeSession(String accessTokenHash) {
        if (accessTokenHash == null) return;
        if (refreshSchema()) {
            List<String> families = jdbc.queryForList("""
                    SELECT refresh_family_id::text FROM api_tokens
                    WHERE token_hash = ? AND refresh_family_id IS NOT NULL
                    """, String.class, accessTokenHash);
            for (String family : families) revokeFamily(UUID.fromString(family));
        }
        jdbc.update("DELETE FROM api_tokens WHERE token_hash = ?", accessTokenHash);
    }

    /** Ends every refresh token of a user, after a password reset. */
    public void revokeRefreshTokens(long userId) {
        if (refreshSchema()) {
            jdbc.update("DELETE FROM api_refresh_tokens WHERE user_id = ?", userId);
        }
    }

    /**
     * Ends every session of a user except the one holding keepAccessHash,
     * after a password change.
     */
    public void revokeOtherSessions(long userId, String keepAccessHash) {
        if (refreshSchema()) {
            jdbc.update("""
                    DELETE FROM api_refresh_tokens
                    WHERE user_id = ? AND family_id IS DISTINCT FROM (
                        SELECT refresh_family_id FROM api_tokens WHERE token_hash = ?)
                    """, userId, keepAccessHash);
        }
        jdbc.update("DELETE FROM api_tokens WHERE user_id = ? AND token_hash <> ?",
                userId, keepAccessHash);
    }

    private Issued issueInFamily(long userId, UUID family) {
        String access = newToken();
        String refresh = newToken();
        insertAccess(userId, access, ACCESS_TTL, family);
        jdbc.update("""
                INSERT INTO api_refresh_tokens (user_id, family_id, token_hash, expires_at)
                VALUES (?, ?::uuid, ?, ?)
                """, userId, family.toString(), TokenAuthFilter.sha256(refresh),
                Timestamp.from(Instant.now().plus(REFRESH_TTL)));
        // Expired rows of this user are no longer useful.
        jdbc.update("DELETE FROM api_tokens WHERE user_id = ? AND expires_at <= NOW()", userId);
        jdbc.update("""
                DELETE FROM api_refresh_tokens
                WHERE user_id = ? AND expires_at <= NOW() - INTERVAL '1 day'
                """, userId);
        return new Issued(access, ACCESS_TTL, refresh);
    }

    private void insertAccess(long userId, String token, Duration ttl, UUID family) {
        Timestamp expires = Timestamp.from(Instant.now().plus(ttl));
        if (family == null) {
            jdbc.update("INSERT INTO api_tokens (user_id, token_hash, expires_at) VALUES (?, ?, ?)",
                    userId, TokenAuthFilter.sha256(token), expires);
        } else {
            jdbc.update("""
                    INSERT INTO api_tokens (user_id, token_hash, expires_at, refresh_family_id)
                    VALUES (?, ?, ?, ?::uuid)
                    """, userId, TokenAuthFilter.sha256(token), expires, family.toString());
        }
    }

    private void revokeFamily(UUID family) {
        jdbc.update("DELETE FROM api_refresh_tokens WHERE family_id = ?::uuid", family.toString());
        jdbc.update("DELETE FROM api_tokens WHERE refresh_family_id = ?::uuid", family.toString());
    }

    /** 256 random bits as 64 hex characters. */
    private String newToken() {
        byte[] bytes = new byte[32];
        random.nextBytes(bytes);
        return HexFormat.of().formatHex(bytes);
    }

    private boolean refreshSchema() {
        if (refreshSchemaFound) return true;
        try {
            refreshSchemaFound = Boolean.TRUE.equals(jdbc.queryForObject("""
                    SELECT to_regclass('public.api_refresh_tokens') IS NOT NULL
                       AND EXISTS (SELECT 1 FROM information_schema.columns
                                   WHERE table_schema = 'public' AND table_name = 'api_tokens'
                                     AND column_name = 'refresh_family_id')
                    """, Boolean.class));
        } catch (DataAccessException exception) {
            refreshSchemaFound = false;
        }
        return refreshSchemaFound;
    }
}

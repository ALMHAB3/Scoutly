package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.ArgumentMatchers.*;
import static org.mockito.Mockito.*;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.jdbc.core.JdbcTemplate;

class SessionTokenServiceTest {
    private static final String OLD = "a".repeat(64);
    private final JdbcTemplate jdbc = mock(JdbcTemplate.class);
    private final SessionTokenService service = new SessionTokenService(jdbc);

    @BeforeEach
    void schemaInstalled() {
        when(jdbc.queryForObject(contains("to_regclass"), eq(Boolean.class))).thenReturn(true);
    }

    @Test
    void signInGivesAShortAccessTokenAndARefreshToken() {
        Map<String, Object> issued = service.issue(7, true).toMap();
        assertEquals(3600L, issued.get("expires_in"));
        assertTrue(issued.get("refresh_token").toString().matches("[0-9a-f]{64}"));
        assertNotEquals(issued.get("token"), issued.get("refresh_token"));
        verify(jdbc).update(contains("INSERT INTO api_refresh_tokens"), eq(7L), anyString(),
                eq(TokenAuthFilter.sha256(issued.get("refresh_token").toString())), any());
    }

    @Test
    void olderAppsAndDatabasesKeepTheThirtyDayToken() {
        assertNull(service.issue(7, false).refreshToken());
        when(jdbc.queryForObject(contains("to_regclass"), eq(Boolean.class))).thenReturn(false);
        SessionTokenService.Issued issued = new SessionTokenService(jdbc).issue(7, true);
        assertNull(issued.refreshToken());
        assertEquals(SessionTokenService.LEGACY_ACCESS_TTL, issued.accessTtl());
        verify(jdbc, never()).update(contains("api_refresh_tokens"), any(Object[].class));
    }

    @Test
    void rotatesOnlyWhenTheDatabaseAccepts() {
        when(jdbc.queryForMap(contains("zentrip_rotate_refresh_token"),
                eq(TokenAuthFilter.sha256(OLD)), any(), any(), any(), any()))
                .thenReturn(Map.of("user_id", 7L, "outcome", "ok"))
                .thenReturn(Map.of("user_id", 7L, "outcome", "reused"));
        assertNotNull(service.refresh(OLD).issued().refreshToken());
        SessionTokenService.Refreshed reused = service.refresh(OLD);
        assertNull(reused.issued());
        assertEquals("INVALID_REFRESH_TOKEN", reused.failure());
    }

    @Test
    void malformedTokensNeverReachTheDatabase() {
        for (String token : new String[] {null, "", "x", OLD.toUpperCase()}) {
            assertNull(service.refresh(token).issued());
        }
        verify(jdbc, never()).queryForMap(anyString(), any(Object[].class));
    }

    @Test
    void signOutEndsTheWholeSession() {
        String family = "11111111-1111-1111-1111-111111111111";
        when(jdbc.queryForList(contains("refresh_family_id"), eq(String.class), eq("hash")))
                .thenReturn(List.of(family));
        service.revokeSession("hash");
        verify(jdbc).update(contains("DELETE FROM api_refresh_tokens WHERE family_id"), eq(family));
        verify(jdbc).update(contains("DELETE FROM api_tokens WHERE refresh_family_id"), eq(family));
    }
}

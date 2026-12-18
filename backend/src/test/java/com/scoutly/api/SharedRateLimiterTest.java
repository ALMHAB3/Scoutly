package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.time.Duration;
import javax.sql.DataSource;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.SimpleTransactionStatus;

class SharedRateLimiterTest {
    private static final String HIT = "SELECT public.zentrip_rate_limit_hit(?, ?, ?)";

    @Test
    void allowsEverythingUntilTheMigrationIsInstalled() {
        JdbcTemplate jdbc = jdbc(false);

        assertTrue(limiter(jdbc).tryAcquire("register", "203.0.113.9", Duration.ofHours(1), 5));

        verify(jdbc, never()).queryForObject(eq(HIT), eq(Boolean.class), any(), any(), any());
    }

    @Test
    void sendsOnlyAHashOfTheKeyAndHonoursARefusal() {
        JdbcTemplate jdbc = jdbc(true);
        String hash = SharedRateLimiter.sha256("register\n203.0.113.9");
        when(jdbc.queryForObject(HIT, Boolean.class, hash, 3600, 5)).thenReturn(false);

        assertFalse(limiter(jdbc).tryAcquire("register", "203.0.113.9", Duration.ofHours(1), 5));
        verify(jdbc).execute("SET LOCAL ROLE zentrip_api_runtime");
    }

    @Test
    void fallsBackToAllowedWhenTheDatabaseCallFails() {
        JdbcTemplate jdbc = jdbc(true);
        when(jdbc.queryForObject(eq(HIT), eq(Boolean.class), anyString(), any(), any()))
                .thenThrow(new DataAccessResourceFailureException("down"));

        assertTrue(limiter(jdbc).tryAcquire("seat-hold", "7", Duration.ofHours(1), 6));
    }

    private static JdbcTemplate jdbc(boolean installed) {
        JdbcTemplate jdbc = mock(JdbcTemplate.class);
        when(jdbc.getDataSource()).thenReturn(mock(DataSource.class));
        when(jdbc.queryForObject(contains("to_regprocedure"), eq(Boolean.class)))
                .thenReturn(installed);
        when(jdbc.queryForObject(contains("current_user"), eq(Boolean.class)))
                .thenReturn(false);
        return jdbc;
    }

    @SuppressWarnings("unchecked")
    private static SharedRateLimiter limiter(JdbcTemplate jdbc) {
        PlatformTransactionManager manager = mock(PlatformTransactionManager.class);
        when(manager.getTransaction(any(TransactionDefinition.class)))
                .thenReturn(new SimpleTransactionStatus(true));
        ObjectProvider<PlatformTransactionManager> provider = mock(ObjectProvider.class);
        when(provider.getIfAvailable()).thenReturn(manager);
        return new SharedRateLimiter(jdbc, provider);
    }
}

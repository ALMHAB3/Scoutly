package com.scoutly.api;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import javax.sql.DataSource;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.SimpleTransactionStatus;

class LandmarkCachePurgeJobTest {
    private static final String PURGE =
            "SELECT public.zentrip_purge_expired_landmark_areas()";

    @Test
    void doesNothingUntilTheMigrationIsInstalled() {
        JdbcTemplate jdbc = jdbc();
        when(jdbc.queryForObject(any(String.class), eq(Boolean.class))).thenReturn(false);

        new LandmarkCachePurgeJob(jdbc, provider()).purgeExpiredAreas();

        verify(jdbc, never()).queryForObject(PURGE, Integer.class);
    }

    @Test
    void purgesInBatchesAsTheRuntimeRole() {
        JdbcTemplate jdbc = jdbc();
        when(jdbc.queryForObject(any(String.class), eq(Boolean.class))).thenReturn(true);
        when(jdbc.queryForObject(PURGE, Integer.class)).thenReturn(5000, 12);

        new LandmarkCachePurgeJob(jdbc, provider()).purgeExpiredAreas();

        verify(jdbc, times(2)).execute("SET LOCAL ROLE zentrip_api_runtime");
        verify(jdbc, times(2)).queryForObject(PURGE, Integer.class);
    }

    private static JdbcTemplate jdbc() {
        JdbcTemplate jdbc = mock(JdbcTemplate.class);
        when(jdbc.getDataSource()).thenReturn(mock(DataSource.class));
        return jdbc;
    }

    @SuppressWarnings("unchecked")
    private static ObjectProvider<PlatformTransactionManager> provider() {
        PlatformTransactionManager manager = mock(PlatformTransactionManager.class);
        when(manager.getTransaction(any(TransactionDefinition.class)))
                .thenReturn(new SimpleTransactionStatus());
        ObjectProvider<PlatformTransactionManager> provider = mock(ObjectProvider.class);
        when(provider.getIfAvailable()).thenReturn(manager);
        return provider;
    }
}

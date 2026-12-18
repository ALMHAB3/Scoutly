package com.scoutly.api;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Periodically removes landmark search-area cache rows that expired more than
 * 30 days ago. The delete runs inside the database function installed by
 * migration 20261218_landmark_search_area_purge, as the runtime role. Until
 * that migration is applied the job does nothing.
 */
@Component
public class LandmarkCachePurgeJob {
    private static final Logger LOG = LoggerFactory.getLogger(LandmarkCachePurgeJob.class);
    private static final int MAX_BATCHES_PER_RUN = 20;
    private static final int BATCH_SIZE = 5000;

    private final JdbcTemplate jdbc;
    private final TransactionTemplate transaction;
    private volatile Boolean functionAvailable;

    public LandmarkCachePurgeJob(
            JdbcTemplate jdbc,
            ObjectProvider<PlatformTransactionManager> transactionManagers) {
        this.jdbc = jdbc;
        PlatformTransactionManager manager = transactionManagers.getIfAvailable();
        this.transaction = manager == null ? null : new TransactionTemplate(manager);
    }

    @Scheduled(initialDelayString = "${landmark.cache-purge.initial-delay-ms:600000}",
            fixedDelayString = "${landmark.cache-purge.interval-ms:21600000}")
    public void purgeExpiredAreas() {
        if (transaction == null || jdbc.getDataSource() == null) return;
        try {
            if (!functionAvailable()) return;
            int total = 0;
            for (int batch = 0; batch < MAX_BATCHES_PER_RUN; batch++) {
                Integer removed = transaction.execute(status -> {
                    jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
                    return jdbc.queryForObject(
                            "SELECT public.zentrip_purge_expired_landmark_areas()",
                            Integer.class);
                });
                int count = removed == null ? 0 : removed;
                total += count;
                if (count < BATCH_SIZE) break;
            }
            if (total > 0) {
                LOG.info("Removed {} expired landmark search-area cache rows", total);
            }
        } catch (DataAccessException exception) {
            LOG.warn("Landmark cache purge failed; it will be retried on the next run");
        }
    }

    private boolean functionAvailable() {
        if (Boolean.TRUE.equals(functionAvailable)) return true;
        Boolean found = jdbc.queryForObject(
                "SELECT to_regprocedure('public.zentrip_purge_expired_landmark_areas()') IS NOT NULL",
                Boolean.class);
        boolean available = Boolean.TRUE.equals(found);
        if (!available && functionAvailable == null) {
            LOG.info("Landmark cache purge migration is not installed; skipping purge");
        }
        // A missing function is checked again on the next run, so applying
        // the migration later needs no restart.
        functionAvailable = available;
        return available;
    }
}

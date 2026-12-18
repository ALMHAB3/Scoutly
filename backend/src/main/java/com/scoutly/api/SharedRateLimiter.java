package com.scoutly.api;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Duration;
import java.util.HexFormat;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.TransactionException;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Rate limits kept in the database, so they survive restarts and are shared by
 * every backend instance. Callers keep their in-memory limiter and require
 * both to allow a request: the in-memory one still counts attempts whose
 * request transaction later rolls back.
 *
 * Until migration 20261218_shared_rate_limits is applied, or whenever the
 * database call fails, every method answers "allowed" and the in-memory
 * limiters alone apply. Keys are hashed before they reach the database, so
 * client addresses and emails are never stored.
 */
@Component
public class SharedRateLimiter {
    private static final Logger LOG = LoggerFactory.getLogger(SharedRateLimiter.class);
    private static final long RECHECK_NANOS = TimeUnit.MINUTES.toNanos(10);

    private final JdbcTemplate jdbc;
    private final TransactionTemplate savepoint;
    private final AtomicBoolean failureLogged = new AtomicBoolean();
    private volatile boolean available;
    private volatile long nextCheckNanos = System.nanoTime();

    public SharedRateLimiter(
            JdbcTemplate jdbc,
            ObjectProvider<PlatformTransactionManager> transactionManagers) {
        this.jdbc = jdbc;
        PlatformTransactionManager manager = transactionManagers.getIfAvailable();
        if (manager == null) {
            this.savepoint = null;
        } else {
            // A savepoint inside the request transaction, or a transaction of
            // its own outside one, so a failed call never aborts the request.
            this.savepoint = new TransactionTemplate(manager);
            this.savepoint.setPropagationBehavior(TransactionDefinition.PROPAGATION_NESTED);
        }
    }

    /** Records one event for the key unless it already has max events in the window. */
    public boolean tryAcquire(String scope, String key, Duration window, int max) {
        Boolean allowed = call("SELECT public.zentrip_rate_limit_hit(?, ?, ?)",
                scope, key, window, max);
        return allowed == null || allowed;
    }

    /** Whether the key has fewer than max events in the window, without recording one. */
    public boolean allowed(String scope, String key, Duration window, int max) {
        Boolean allowed = call("SELECT public.zentrip_rate_limit_allowed(?, ?, ?)",
                scope, key, window, max);
        return allowed == null || allowed;
    }

    private Boolean call(String sql, String scope, String key, Duration window, int max) {
        if (savepoint == null || jdbc.getDataSource() == null || !functionsAvailable()) {
            return null;
        }
        String keyHash = sha256(scope + "\n" + key);
        int seconds = (int) Math.max(1, window.toSeconds());
        try {
            return savepoint.execute(status -> {
                // Requests under row security already run as the runtime role;
                // public auth endpoints run as the login and switch only for
                // this call, then switch back inside the same transaction.
                boolean switchRole = !Boolean.TRUE.equals(jdbc.queryForObject(
                        "SELECT current_user = 'zentrip_api_runtime'", Boolean.class));
                if (switchRole) jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
                Boolean result = jdbc.queryForObject(sql, Boolean.class, keyHash, seconds, max);
                if (switchRole && !status.isNewTransaction()) jdbc.execute("SET LOCAL ROLE NONE");
                return result;
            });
        } catch (DataAccessException | TransactionException exception) {
            if (failureLogged.compareAndSet(false, true)) {
                LOG.warn("Shared rate limit unavailable; using in-memory limits only");
            }
            return null;
        }
    }

    private boolean functionsAvailable() {
        if (available) return true;
        long now = System.nanoTime();
        if (now - nextCheckNanos < 0) return false;
        nextCheckNanos = now + RECHECK_NANOS;
        try {
            available = Boolean.TRUE.equals(jdbc.queryForObject("""
                    SELECT to_regprocedure('public.zentrip_rate_limit_hit(text,integer,integer)') IS NOT NULL
                       AND to_regprocedure('public.zentrip_rate_limit_allowed(text,integer,integer)') IS NOT NULL
                    """, Boolean.class));
        } catch (DataAccessException exception) {
            available = false;
        }
        return available;
    }

    static String sha256(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException exception) {
            throw new IllegalStateException("SHA-256 is not available", exception);
        }
    }
}

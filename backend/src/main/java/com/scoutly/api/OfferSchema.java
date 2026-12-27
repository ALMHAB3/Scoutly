package com.scoutly.api;

import org.springframework.jdbc.core.JdbcTemplate;

/** Which optional columns the offers table already has. */
final class OfferSchema {
    private OfferSchema() { }

    static boolean hasFlightLinkColumn(JdbcTemplate jdbc) {
        Boolean exists = jdbc.queryForObject("""
                SELECT EXISTS (
                    SELECT 1
                    FROM pg_attribute
                    WHERE attrelid = to_regclass('public.offers')
                      AND attname = 'flight_listing_id'
                      AND NOT attisdropped
                )
                """, Boolean.class);
        return Boolean.TRUE.equals(exists);
    }
}

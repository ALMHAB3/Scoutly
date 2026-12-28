package com.scoutly.api;

import org.springframework.jdbc.core.JdbcTemplate;

/** Which optional columns the offers table already has. */
final class OfferSchema {
    private OfferSchema() { }

    static boolean hasFlightLinkColumn(JdbcTemplate jdbc) {
        return hasColumn(jdbc, "flight_listing_id");
    }

    /** The price before a discount; migration 20261228_admin_requests. */
    static boolean hasOriginalPriceColumn(JdbcTemplate jdbc) {
        return hasColumn(jdbc, "original_price_per_person");
    }

    private static boolean hasColumn(JdbcTemplate jdbc, String name) {
        Boolean exists = jdbc.queryForObject("""
                SELECT EXISTS (
                    SELECT 1
                    FROM pg_attribute
                    WHERE attrelid = to_regclass('public.offers')
                      AND attname = '%s'
                      AND NOT attisdropped
                )
                """.formatted(name), Boolean.class);
        return Boolean.TRUE.equals(exists);
    }
}

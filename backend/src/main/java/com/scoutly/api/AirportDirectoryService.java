package com.scoutly.api;

import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.BadSqlGrammarException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.sql.SQLException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;

@Service
public class AirportDirectoryService {
    private static final int DEFAULT_LIMIT = 50;
    private static final int COUNTRY_LIMIT = 1_000;
    private static final int NEAREST_LIMIT = 5;
    private static final Pattern AIRPORT_CODE = Pattern.compile("(?i)^[a-z]{3,4}$");

    private static final String AIRPORT_COLUMNS = """
            TRIM(code) AS code, TRIM(icao_code) AS icao_code, city, airport_name,
            country, region, latitude, longitude, airport_type, is_major,
            scheduled_service, TRIM(iso_country) AS iso_country, keywords,
            wikipedia_link, source_provider
            """;
    private static final String AIRPORT_ORDER = """
            ORDER BY is_major DESC,
                     CASE airport_type
                       WHEN 'large_airport' THEN 0
                       WHEN 'medium_airport' THEN 1
                       WHEN 'small_airport' THEN 2
                       ELSE 3
                     END,
                     LOWER(city), LOWER(airport_name), code
            """;

    private final JdbcTemplate jdbc;
    private final GeoapifyAirportService geoapifyAirportService;

    public AirportDirectoryService(
            JdbcTemplate jdbc,
            GeoapifyAirportService geoapifyAirportService) {
        this.jdbc = jdbc;
        this.geoapifyAirportService = geoapifyAirportService;
    }

    public Map<String, Object> search(String requestedQuery) {
        String query = requestedQuery == null ? "" : requestedQuery.trim();
        Map<String, Object> result;
        try {
            result = searchDirectory(query);
        } catch (BadSqlGrammarException exception) {
            if (!isMissingDirectorySchema(exception)) throw exception;
            result = legacyFallback(query);
        }
        return libyaOnly(result);
    }

    /** True when the IATA code belongs to a Libyan airport. */
    public boolean isLibyanAirport(String code) {
        String normalized = code == null ? "" : code.trim().toUpperCase(Locale.ROOT);
        if (LibyaScope.KNOWN_AIRPORT_CODES.contains(normalized)) return true;
        if (!normalized.matches("[A-Z0-9]{3}")) return false;
        try {
            Integer count = jdbc.queryForObject("""
                    SELECT COUNT(*) FROM airports
                    WHERE UPPER(TRIM(code)) = ?
                      AND (UPPER(TRIM(iso_country)) = 'LY' OR LOWER(TRIM(country)) = 'libya')
                    """, Integer.class, normalized);
            return count != null && count > 0;
        } catch (DataAccessException exception) {
            return false;
        }
    }

    /** Drops any airport outside Libya from a directory response. */
    @SuppressWarnings("unchecked")
    private static Map<String, Object> libyaOnly(Map<String, Object> result) {
        Map<String, Object> filtered = new LinkedHashMap<>(result);
        if (result.get("airports") instanceof List<?> airports) {
            List<Map<String, Object>> kept = airports.stream()
                    .filter(Map.class::isInstance)
                    .map(airport -> (Map<String, Object>) airport)
                    .filter(AirportDirectoryService::isLibyanAirportRow)
                    .toList();
            if (kept.size() != airports.size()) {
                filtered.put("total", kept.size());
                filtered.put("has_more", false);
            }
            filtered.put("airports", kept);
        }
        if (result.get("resolved_location") instanceof Map<?, ?> location
                && LibyaScope.isKnownOutside(location)) {
            filtered.remove("resolved_location");
        }
        boolean empty = filtered.get("airports") instanceof List<?> a && a.isEmpty();
        if (empty && !filtered.containsKey("message")) {
            filtered.put("message", LibyaScope.OUTSIDE_LIBYA_MESSAGE);
        }
        return filtered;
    }

    private static boolean isLibyanAirportRow(Map<String, Object> airport) {
        Object iso = airport.get("iso_country");
        if (iso != null && !String.valueOf(iso).isBlank()) {
            return LibyaScope.isLibya(String.valueOf(iso));
        }
        Object country = airport.get("country");
        if (country != null && !String.valueOf(country).isBlank()) {
            return LibyaScope.isLibya(String.valueOf(country));
        }
        // No country data (only possible with a legacy directory): rely on the SQL filter.
        return true;
    }

    private Map<String, Object> searchDirectory(String searchText) {
        List<Map<String, Object>> airports;
        String queryType;

        if (searchText.isBlank()) {
            airports = jdbc.queryForList("""
                    SELECT %s
                    FROM airports
                    WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                    %s
                    LIMIT ?
                    """.formatted(AIRPORT_COLUMNS, AIRPORT_ORDER), DEFAULT_LIMIT);
            queryType = "popular_airports";
        } else if (AIRPORT_CODE.matcher(searchText).matches()
                && !(airports = exactAirport(searchText)).isEmpty()) {
            airports = decorate(airports);
            queryType = "airport_code";
        } else {
            String[] cityAndCountry = splitCityCountry(searchText);
            String city = cityAndCountry[0];
            String country = cityAndCountry[1];
            if (isCountryQuery(searchText)) {
                airports = countryAirports(searchText, COUNTRY_LIMIT);
                queryType = "country";
            } else if (isCityQuery(city, country)) {
                airports = cityAirports(city, country, COUNTRY_LIMIT);
                queryType = "city";
            } else {
                airports = fuzzyAirports(searchText, DEFAULT_LIMIT);
                queryType = isAirportNameQuery(airports) ? "airport_name" : "search";
            }
        }

        if (airports.isEmpty()) {
            return airportsNearPlace(searchText);
        }

        int total = isCountryQuery(searchText)
                ? Math.max(airports.size(), countryCount(searchText))
                : airports.size();
        return response(searchText, queryType, airports, null, total);
    }

    private List<Map<String, Object>> exactAirport(String query) {
        return decorate(jdbc.queryForList("""
                SELECT %s
                FROM airports
                WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                  AND (UPPER(TRIM(code)) = UPPER(?) OR UPPER(TRIM(icao_code)) = UPPER(?))
                ORDER BY CASE WHEN UPPER(TRIM(code)) = UPPER(?) THEN 0 ELSE 1 END
                LIMIT 1
                """.formatted(AIRPORT_COLUMNS), query, query, query));
    }

    private List<Map<String, Object>> countryAirports(String query, int limit) {
        String countryCode = countryCodeAlias(query);
        return decorate(jdbc.queryForList("""
                SELECT %s
                FROM airports
                WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                  AND (LOWER(country) = LOWER(?) OR UPPER(TRIM(iso_country)) = UPPER(?))
                %s
                LIMIT ?
                """.formatted(AIRPORT_COLUMNS, AIRPORT_ORDER), query, countryCode, limit));
    }

    private List<Map<String, Object>> cityAirports(
            String city, String country, int limit) {
        String countryCode = countryCodeAlias(country);
        if (country.isBlank()) {
            return decorate(jdbc.queryForList("""
                    SELECT %s
                    FROM airports
                    WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                      AND (LOWER(city) = LOWER(?)
                           OR LOWER(airport_name) LIKE LOWER(?) || ' %%')
                    %s
                    LIMIT ?
                    """.formatted(AIRPORT_COLUMNS, AIRPORT_ORDER), city, city, limit));
        }
        return decorate(jdbc.queryForList("""
                SELECT %s
                FROM airports
                WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                  AND (LOWER(city) = LOWER(?)
                       OR LOWER(airport_name) LIKE LOWER(?) || ' %%')
                  AND (LOWER(country) = LOWER(?) OR UPPER(TRIM(iso_country)) = UPPER(?)
                       OR POSITION(LOWER(?) IN LOWER(country)) > 0)
                %s
                LIMIT ?
                """.formatted(AIRPORT_COLUMNS, AIRPORT_ORDER),
                city, city, country, countryCode, country, limit));
    }

    private List<Map<String, Object>> fuzzyAirports(String query, int limit) {
        String[] cityAndCountry = splitCityCountry(query);
        String search = cityAndCountry[0];
        String country = cityAndCountry[1];
        if (!country.isBlank()) {
            return cityAirports(search, country, limit);
        }
        return decorate(jdbc.queryForList("""
                SELECT %s
                FROM airports
                WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                  AND (
                    POSITION(LOWER(?) IN LOWER(TRIM(code))) > 0
                    OR POSITION(LOWER(?) IN LOWER(TRIM(icao_code))) > 0
                    OR POSITION(LOWER(?) IN LOWER(city)) > 0
                    OR POSITION(LOWER(?) IN LOWER(airport_name)) > 0
                    OR POSITION(LOWER(?) IN LOWER(country)) > 0
                    OR POSITION(LOWER(?) IN LOWER(COALESCE(keywords, ''))) > 0
                  )
                ORDER BY
                  CASE
                    WHEN LOWER(TRIM(code)) = LOWER(?) THEN 0
                    WHEN LOWER(TRIM(icao_code)) = LOWER(?) THEN 1
                    WHEN LOWER(city) = LOWER(?) THEN 2
                    WHEN LOWER(airport_name) = LOWER(?) THEN 3
                    WHEN LOWER(airport_name) LIKE LOWER(?) || '%%' THEN 4
                    WHEN LOWER(city) LIKE LOWER(?) || '%%' THEN 5
                    ELSE 6
                  END,
                  is_major DESC,
                  CASE airport_type
                    WHEN 'large_airport' THEN 0
                    WHEN 'medium_airport' THEN 1
                    WHEN 'small_airport' THEN 2
                    ELSE 3
                  END,
                  LOWER(city), LOWER(airport_name), code
                LIMIT ?
                """.formatted(AIRPORT_COLUMNS),
                query, query, query, query, query, query,
                query, query, query, query, query, query, limit));
    }

    private boolean isCountryQuery(String query) {
        String countryCode = countryCodeAlias(query);
        Integer count = jdbc.queryForObject("""
                SELECT COUNT(*)
                FROM airports
                WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                  AND (LOWER(country) = LOWER(?) OR UPPER(TRIM(iso_country)) = UPPER(?))
                """, Integer.class, query, countryCode);
        return count != null && count > 0;
    }

    private int countryCount(String query) {
        String countryCode = countryCodeAlias(query);
        Integer count = jdbc.queryForObject("""
                SELECT COUNT(*)
                FROM airports
                WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                  AND (LOWER(country) = LOWER(?) OR UPPER(TRIM(iso_country)) = UPPER(?))
                """, Integer.class, query, countryCode);
        return count == null ? 0 : count;
    }

    private boolean isCityQuery(String city, String country) {
        if (city.isBlank()) return false;
        String countryCode = countryCodeAlias(country);
        Integer count = country.isBlank()
                ? jdbc.queryForObject("""
                        SELECT COUNT(*) FROM airports
                        WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY' AND LOWER(city) = LOWER(?)
                        """, Integer.class, city)
                : jdbc.queryForObject("""
                        SELECT COUNT(*) FROM airports
                        WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                          AND LOWER(city) = LOWER(?)
                          AND (LOWER(country) = LOWER(?)
                               OR UPPER(TRIM(iso_country)) = UPPER(?)
                               OR POSITION(LOWER(?) IN LOWER(country)) > 0)
                        """, Integer.class, city, country, countryCode, country);
        return count != null && count > 0;
    }

    private boolean isAirportNameQuery(List<Map<String, Object>> airports) {
        return !airports.isEmpty()
                && airports.stream().anyMatch(airport -> {
                    String type = String.valueOf(airport.getOrDefault("airport_type", ""));
                    return !type.isBlank();
                });
    }

    /** The airports closest to a town or place that has none of its own. */
    private Map<String, Object> airportsNearPlace(String searchText) {
        GeoapifyAirportService.GeocodedPlace location = resolvePlace(searchText);
        if (location == null) {
            return response(searchText, "no_match", List.of(),
                    "No matching airport, city, or country was found.", 0);
        }
        List<Map<String, Object>> nearest =
                nearestAirports(location.latitude(), location.longitude(), NEAREST_LIMIT);
        Map<String, Object> resolvedLocation = new LinkedHashMap<>();
        resolvedLocation.put("name", location.name());
        resolvedLocation.put("city", location.city());
        resolvedLocation.put("country", location.country());
        resolvedLocation.put("latitude", location.latitude());
        resolvedLocation.put("longitude", location.longitude());
        resolvedLocation.put("result_type", location.resultType());
        resolvedLocation.put("wikidata_id", location.wikidataId());
        Map<String, Object> result =
                response(searchText, "nearest", nearest, null, nearest.size());
        result.put("resolved_location", resolvedLocation);
        return result;
    }

    private List<Map<String, Object>> nearestAirports(
            double latitude, double longitude, int limit) {
        if (!Double.isFinite(latitude) || !Double.isFinite(longitude)
                || latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
            return List.of();
        }
        return decorate(jdbc.queryForList("""
                SELECT %s,
                    6371.0 * 2 * ASIN(SQRT(LEAST(1.0,
                        POWER(SIN(RADIANS(latitude - ?) / 2), 2)
                        + COS(RADIANS(?)) * COS(RADIANS(latitude))
                        * POWER(SIN(RADIANS(longitude - ?) / 2), 2)
                    ))) AS distance_km
                FROM airports
                WHERE scheduled_service = TRUE
                  AND UPPER(TRIM(iso_country)) = 'LY'
                  AND latitude IS NOT NULL AND longitude IS NOT NULL
                ORDER BY distance_km ASC, is_major DESC, code ASC
                LIMIT ?
                """.formatted(AIRPORT_COLUMNS), latitude, latitude, longitude, limit));
    }

    private static String[] splitCityCountry(String query) {
        String[] parts = query.split(",", 2);
        return parts.length == 1
                ? new String[] {parts[0].trim(), ""}
                : new String[] {parts[0].trim(), parts[1].trim()};
    }

    private static String countryCodeAlias(String value) {
        return switch (value.trim().toUpperCase(Locale.ROOT)) {
            case "UK", "GREAT BRITAIN", "UNITED KINGDOM" -> "GB";
            case "USA", "UNITED STATES", "UNITED STATES OF AMERICA" -> "US";
            case "UAE" -> "AE";
            case "TURKEY", "TURKIYE", "TÜRKIYE" -> "TR";
            default -> value.trim().toUpperCase(Locale.ROOT);
        };
    }

    private GeoapifyAirportService.GeocodedPlace resolvePlace(String requestedText) {
        String[] parts = splitCityCountry(requestedText);
        if (!parts[1].isBlank() && !LibyaScope.isLibya(parts[1])) return null;
        GeoapifyAirportService.GeocodedPlace place =
                geoapifyAirportService.resolveLocation(parts[0], LibyaScope.COUNTRY_CODE);
        if (place == null
                || !LibyaScope.contains(place.latitude(), place.longitude())) {
            return null;
        }
        return place;
    }

    private static List<Map<String, Object>> decorate(
            List<Map<String, Object>> airports) {
        return airports.stream().map(airport -> {
            Map<String, Object> result = new LinkedHashMap<>(airport);
            boolean major = Boolean.TRUE.equals(result.get("is_major"));
            result.put("priority", major ? "major" : "minor");
            result.put("code", String.valueOf(result.getOrDefault("code", "")).trim());
            result.put("icao_code",
                    String.valueOf(result.getOrDefault("icao_code", "")).trim());
            return result;
        }).toList();
    }

    private Map<String, Object> legacyFallback(String query) {
        List<Map<String, Object>> airports;
        try {
            String pattern = "%" + query.toLowerCase(Locale.ROOT) + "%";
            airports = jdbc.queryForList("""
                    SELECT code, city, airport_name, country, region
                    FROM airports
                    WHERE LOWER(TRIM(country)) = 'libya'
                      AND (? = '' OR LOWER(code) LIKE ? OR LOWER(city) LIKE ?
                          OR LOWER(airport_name) LIKE ? OR LOWER(country) LIKE ?
                          OR LOWER(region) LIKE ?)
                    ORDER BY city, code
                    LIMIT 50
                    """, query.toLowerCase(Locale.ROOT), pattern, pattern, pattern,
                    pattern, pattern);
        } catch (DataAccessException ignored) {
            airports = List.of();
        }
        if (airports.isEmpty() && query.length() >= 2) {
            airports = geoapifyAirportService.search(query);
        }
        return response(query, "search", airports, null, airports.size());
    }

    private static boolean isMissingDirectorySchema(Throwable exception) {
        for (Throwable cause = exception; cause != null; cause = cause.getCause()) {
            if (cause instanceof SQLException sql
                    && ("42703".equals(sql.getSQLState())
                        || "42P01".equals(sql.getSQLState()))) {
                return true;
            }
        }
        return false;
    }

    private static Map<String, Object> response(
            String query,
            String queryType,
            List<Map<String, Object>> airports,
            String message,
            int total) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("query", query);
        result.put("query_type", queryType);
        result.put("airports", airports);
        // Landmarks have their own search; app versions before that read this list.
        result.put("landmarks", List.of());
        result.put("total", total);
        result.put("has_more", total > airports.size());
        result.put("source", "OurAirports");
        result.put("airport_attribution", "OurAirports public-domain airport data");
        if (message != null) result.put("message", message);
        return result;
    }
}

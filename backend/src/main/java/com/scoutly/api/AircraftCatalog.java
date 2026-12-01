package com.scoutly.api;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;

/**
 * Aircraft types flown by Libyan airlines, with a single-class economy seat
 * map for each (layout, rows and extra-legroom/exit rows). Seat counts are
 * typical all-economy configurations, not a specific airline's cabin.
 */
final class AircraftCatalog {
    static final int MAX_ROWS = 40;

    /** Seat letters per layout, using the letters airlines print on seats. */
    static final Map<String, List<String>> LAYOUT_LETTERS = Map.of(
            "2-2", List.of("A", "B", "C", "D"),
            "3-3", List.of("A", "B", "C", "D", "E", "F"),
            "2-4-2", List.of("A", "C", "D", "E", "F", "G", "H", "K"));

    record Type(String id, String name, String layout, int rows, List<Integer> legroomRows) {
        List<String> letters() {
            return LAYOUT_LETTERS.get(layout);
        }

        int capacity() {
            return rows * letters().size();
        }
    }

    private static final Map<String, Type> TYPES = new LinkedHashMap<>();

    static {
        // Regional aircraft, 2-2.
        add("atr42", "ATR 42", "2-2", 12, 1, 6);
        add("atr72", "ATR 72", "2-2", 16, 1, 7, 8);
        add("dash8_300", "De Havilland Dash 8-300", "2-2", 13, 1, 7);
        add("crj200", "Bombardier CRJ200", "2-2", 13, 1, 7);
        add("crj900", "Bombardier CRJ900", "2-2", 22, 1, 11);
        add("embraer_e170", "Embraer E170", "2-2", 19, 1, 10);
        add("embraer_e190", "Embraer E190", "2-2", 25, 1, 12);
        // Single-aisle jets, 3-3.
        add("airbus_a319", "Airbus A319", "3-3", 24, 1, 10);
        add("airbus_a320", "Airbus A320", "3-3", 30, 1, 11, 12);
        add("airbus_a320neo", "Airbus A320neo", "3-3", 30, 1, 11, 12);
        add("airbus_a321", "Airbus A321", "3-3", 36, 1, 10, 22);
        add("boeing_737_300", "Boeing 737-300", "3-3", 24, 1, 11);
        add("boeing_737_400", "Boeing 737-400", "3-3", 28, 1, 13, 14);
        add("boeing_737_800", "Boeing 737-800", "3-3", 32, 1, 15, 16);
        // Twin-aisle jets, 2-4-2.
        add("airbus_a300_600", "Airbus A300-600", "2-4-2", 31, 1, 14);
        add("airbus_a330_200", "Airbus A330-200", "2-4-2", 32, 1, 14);
        add("airbus_a330_300", "Airbus A330-300", "2-4-2", 36, 1, 16);
    }

    private AircraftCatalog() {}

    private static void add(String id, String name, String layout, int rows, Integer... legroom) {
        TYPES.put(id, new Type(id, name, layout, rows, List.of(legroom)));
    }

    static Map<String, Type> all() {
        return TYPES;
    }

    /** Finds a type by id, ignoring case and punctuation ("Airbus A330-200"). */
    static Type find(String rawId) {
        String key = normalizeId(rawId);
        for (Type type : TYPES.values()) {
            if (normalizeId(type.id()).equals(key) || normalizeId(type.name()).equals(key)) {
                return type;
            }
        }
        return null;
    }

    /** The default aircraft for a listing that only names a seat layout. */
    static Type defaultFor(String layout) {
        return switch (layout) {
            case "2-2" -> TYPES.get("atr72");
            case "2-4-2" -> TYPES.get("airbus_a330_200");
            default -> TYPES.get("airbus_a320");
        };
    }

    static String normalizeLayout(String raw) {
        return raw == null ? "" : raw.trim().toLowerCase(Locale.ROOT)
                .replace('×', '-')
                .replace('x', '-')
                .replace('+', '-')
                .replace(" ", "");
    }

    static boolean isSupportedLayout(String layout) {
        return LAYOUT_LETTERS.containsKey(layout);
    }

    static List<String> lettersFor(String layout) {
        return LAYOUT_LETTERS.getOrDefault(layout, LAYOUT_LETTERS.get("3-3"));
    }

    static Set<String> ids() {
        return TYPES.keySet();
    }

    private static String normalizeId(String value) {
        return value == null ? "" : value.toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]", "");
    }
}

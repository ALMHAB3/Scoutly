package com.scoutly.api;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;

/**
 * Libyan cities and best-known landmarks with their Arabic and English names.
 *
 * <p>The landmark provider answers only in English, so Arabic searches and
 * partial names are resolved here first. This is a name-to-location index
 * only: the landmarks shown come from the provider and {@link LandmarkDataset}.
 */
public final class LibyanPlaces {
    /** Places farther than this from every known city keep an empty city. */
    private static final double CITY_LABEL_METERS = 60_000;

    /** {@code city} is the English name of the city the place belongs to. */
    public record Place(
            String name, String nameAr, String city, boolean landmark,
            double latitude, double longitude, List<String> keys, List<String> names) {
        public Place(
                String name, String nameAr, String city, boolean landmark,
                double latitude, double longitude, List<String> keys) {
            this(name, nameAr, city, landmark, latitude, longitude, keys,
                    List.of(name, nameAr));
        }

        String displayName(String language) {
            return isArabic(language) ? nameAr : name;
        }
    }

    static final List<Place> CITIES = List.of(
            city("Tripoli", "طرابلس", 32.8872, 13.1913, "Tarabulus"),
            city("Benghazi", "بنغازي", 32.1167, 20.0686, "Bengasi", "بني غازي"),
            city("Misrata", "مصراتة", 32.3754, 15.0925, "Misurata", "مصراته"),
            city("Khoms", "الخمس", 32.6486, 14.2619, "Al Khums"),
            city("Sabratha", "صبراتة", 32.7934, 12.4885, "Sabrata"),
            city("Shahhat", "شحات", 32.8281, 21.8622, "Shahat"),
            city("Susa", "سوسة", 32.8990, 21.9720, "Sousa"),
            city("Al Bayda", "البيضاء", 32.7627, 21.7551, "Bayda", "Beida"),
            city("Derna", "درنة", 32.7670, 22.6367, "Darnah"),
            city("Tobruk", "طبرق", 32.0836, 23.9764, "Tubruq"),
            city("Al Marj", "المرج", 32.4925, 20.8300, "Marj", "Barce"),
            city("Ajdabiya", "أجدابيا", 30.7554, 20.2263, "Ajdabia", "اجدابية"),
            city("Sirte", "سرت", 31.2089, 16.5887, "Surt"),
            city("Zliten", "زليتن", 32.4674, 14.5687, "Zlitan"),
            city("Bani Walid", "بني وليد", 31.7566, 13.9942),
            city("Tarhuna", "ترهونة", 32.4350, 13.6332, "Tarhona"),
            city("Gharyan", "غريان", 32.1722, 13.0203, "Garian"),
            city("Yafran", "يفرن", 32.0633, 12.5286, "Yefren"),
            city("Nalut", "نالوت", 31.8685, 10.9812),
            city("Zintan", "الزنتان", 31.9315, 12.2529),
            city("Zawiya", "الزاوية", 32.7571, 12.7276, "Az Zawiyah", "Zawia"),
            city("Zuwara", "زوارة", 32.9312, 12.0820, "Zuara", "Zwara"),
            city("Ghadames", "غدامس", 30.1337, 9.5007, "Ghadamis"),
            city("Sebha", "سبها", 27.0377, 14.4283, "Sabha"),
            city("Ubari", "أوباري", 26.5921, 12.7805, "Awbari"),
            city("Murzuq", "مرزق", 25.9155, 13.9184, "Murzuk"),
            city("Germa", "جرمة", 26.5440, 13.0670, "Garma"),
            city("Ghat", "غات", 24.9640, 10.1728),
            city("Hun", "هون", 29.1268, 15.9477, "Houn", "Jufra", "الجفرة"),
            city("Awjila", "أوجلة", 29.1081, 21.2869, "Awjilah", "Augila"),
            city("Kufra", "الكفرة", 24.1789, 23.3103, "Al Kufrah"));

    static final List<Place> LANDMARKS = List.of(
            landmark("Leptis Magna", "لبدة الكبرى", "Khoms", 32.6380, 14.2930,
                    "Lepcis Magna", "Leptis", "لبدة"),
            landmark("Theatre of Sabratha", "مسرح صبراتة الأثري", "Sabratha",
                    32.8054, 12.4850, "Sabratha Theatre", "Roman Theatre of Sabratha",
                    "مسرح صبراتة"),
            landmark("Cyrene", "قورينا", "Shahhat", 32.8250, 21.8580,
                    "Kyrene", "قوريني", "شحات الأثرية"),
            landmark("Temple of Zeus", "معبد زيوس", "Shahhat", 32.8240, 21.8640,
                    "Temple of Zeus Cyrene"),
            landmark("Apollonia", "أبولونيا", "Susa", 32.9020, 21.9720, "ابولونيا"),
            landmark("Ptolemais", "بطوليمايس", "Al Marj", 32.7070, 20.9530,
                    "Tolmeita", "طلميثة", "طلميتة"),
            landmark("Red Castle", "السرايا الحمراء", "Tripoli", 32.8956, 13.1806,
                    "Red Castle of Tripoli", "The Red Castle", "Red Castle Museum",
                    "Assaraya al-Hamra", "السراي الحمراء", "متحف السرايا الحمراء",
                    "قلعة طرابلس"),
            landmark("Arch of Marcus Aurelius", "قوس ماركوس أوريليوس", "Tripoli",
                    32.8983, 13.1753, "Marcus Aurelius Arch", "قوس ماركوس"),
            landmark("Gurgi Mosque", "جامع قرجي", "Tripoli", 32.8986, 13.1747,
                    "مسجد قرجي"),
            landmark("Martyrs' Square", "ميدان الشهداء", "Tripoli", 32.8948, 13.1805,
                    "Green Square", "الساحة الخضراء", "ساحة الشهداء"),
            landmark("Old Town of Ghadames", "مدينة غدامس القديمة", "Ghadames",
                    30.1330, 9.4970, "Old Town Ghadames", "غدامس القديمة"),
            landmark("Tadrart Acacus", "تدرارت أكاكوس", "Ghat", 24.8330, 10.3330,
                    "Acacus Mountains", "Acacus", "جبال أكاكوس", "أكاكوس", "اكاكوس"),
            landmark("Gaberoun", "بحيرة قبرعون", "Ubari", 26.8000, 13.5350,
                    "Gabraoun", "قبرعون", "بحيرات أوباري", "Ubari Lakes"),
            landmark("Waw an Namus", "واو الناموس", "Murzuq", 24.9170, 17.7500));

    private LibyanPlaces() {}

    /** A place named by the text exactly, or whose full name the text contains. */
    static Place resolve(String text) {
        String key = key(text);
        if (key.length() < 2) return null;
        Place exact = first(CITIES, place -> place.keys().contains(key));
        if (exact == null) exact = first(LANDMARKS, place -> place.keys().contains(key));
        if (exact != null) return exact;
        String padded = " " + key + " ";
        Place named = first(LANDMARKS, place -> place.keys().stream()
                .anyMatch(name -> padded.contains(" " + name + " ")));
        return named != null ? named : first(CITIES, place -> place.keys().stream()
                .anyMatch(name -> padded.contains(" " + name + " ")));
    }

    /** The best place for an incomplete name such as "طراب" or "marcus". */
    static Place guess(String text) {
        Place resolved = resolve(text);
        if (resolved != null) return resolved;
        String key = key(text);
        if (key.length() < 3) return null;
        List<Place> ranked = ranked(key);
        return ranked.isEmpty() ? null : ranked.getFirst();
    }

    /** Autocomplete rows; a city is followed by its best-known landmarks. */
    static List<Map<String, Object>> suggest(String text, String language, int limit) {
        String key = key(text);
        if (key.length() < 2) return List.of();
        List<Place> places = new ArrayList<>(ranked(key));
        for (Place place : List.copyOf(places)) {
            if (place.landmark()) continue;
            LANDMARKS.stream()
                    .filter(item -> item.city().equals(place.name()) && !places.contains(item))
                    .forEach(places::add);
        }
        return places.stream().limit(limit).map(place -> {
            Place city = place.landmark() ? cityNamed(place.city()) : place;
            Map<String, Object> row = new LinkedHashMap<>();
            row.put("label", place.displayName(language));
            row.put("city", city == null ? place.city() : city.displayName(language));
            row.put("country", isArabic(language) ? "ليبيا" : LibyaScope.COUNTRY_NAME);
            row.put("country_code", LibyaScope.COUNTRY_CODE);
            row.put("result_type", place.landmark() ? "landmark" : "city");
            row.put("latitude", place.latitude());
            row.put("longitude", place.longitude());
            return row;
        }).toList();
    }

    /**
     * The cities of an incomplete name such as "طر" or "khom", closest first.
     * The article may be left out, and two letters may also be inside a name.
     */
    static List<Place> cities(String typed) {
        String text = LandmarkCatalogService.normalize(typed);
        if (text.isEmpty()) return List.of();
        List<Place> found = CITIES.stream()
                .filter(city -> distance(city, text) < 4)
                // The sort is stable, so the best-known cities stay ahead.
                .sorted(Comparator.comparingInt(city -> distance(city, text)))
                .toList();
        if (!found.isEmpty()) return found;
        Place resolved = resolve(typed);
        return resolved == null || resolved.landmark() ? List.of() : List.of(resolved);
    }

    private static int distance(Place city, String text) {
        int best = 4;
        for (String spelling : city.names()) {
            for (String name : List.of(
                    LandmarkCatalogService.normalize(spelling), key(spelling))) {
                best = Math.min(best, name.equals(text) ? 0
                        : name.startsWith(text) ? 1
                        : name.contains(" " + text) ? 2
                        : text.length() > 1 && name.contains(text) ? 3 : 4);
            }
        }
        return best;
    }

    /** Every spelling of a city; just the text when it does not name one. */
    static List<String> spellings(String city) {
        String key = key(city);
        Place known = key.isEmpty() ? null
                : first(CITIES, place -> place.keys().contains(key));
        return known == null ? List.of(city) : known.names();
    }

    static Place landmarkNamed(Object name) {
        String key = key(Objects.toString(name, ""));
        return key.isEmpty() ? null
                : first(LANDMARKS, place -> place.keys().contains(key));
    }

    static Place nearestCity(Double latitude, Double longitude) {
        if (latitude == null || longitude == null || latitude == 0 && longitude == 0) {
            return null;
        }
        Place nearest = CITIES.stream().min(Comparator.comparingDouble(
                city -> meters(city, latitude, longitude))).orElseThrow();
        return meters(nearest, latitude, longitude) <= CITY_LABEL_METERS ? nearest : null;
    }

    /**
     * Fills in a missing city or country from the coordinates, and the Arabic
     * names of known cities and landmarks. Values already present are kept.
     */
    static Map<String, Object> withLocalNames(Map<?, ?> source) {
        Map<String, Object> place = new LinkedHashMap<>();
        source.forEach((name, value) -> place.put(String.valueOf(name), value));
        Place city = isBlank(place.get("city"))
                ? nearestCity(number(place.get("latitude")), number(place.get("longitude")))
                : cityNamed(place.get("city").toString());
        if (city != null) {
            if (isBlank(place.get("city"))) place.put("city", city.name());
            if (isBlank(place.get("city_ar"))) place.put("city_ar", city.nameAr());
        }
        if (isBlank(place.get("country"))) place.put("country", LibyaScope.COUNTRY_NAME);
        if (isBlank(place.get("country_ar"))) place.put("country_ar", "ليبيا");
        if (isBlank(place.get("name_ar"))) {
            Place landmark = landmarkNamed(place.get("name"));
            if (landmark != null) place.put("name_ar", landmark.nameAr());
        }
        return place;
    }

    /** Comparison form: no diacritics, articles or the word "city". */
    static String key(String value) {
        StringBuilder result = new StringBuilder();
        for (String word : LandmarkCatalogService.normalize(value)
                .replace("ء", "").split(" ")) {
            if (word.length() > 4 && word.startsWith("ال")) word = word.substring(2);
            if (word.isEmpty() || word.equals("al") || word.equals("el")
                    || word.equals("the") || word.equals("مدينه")
                    || word.equals("city")) {
                continue;
            }
            if (!result.isEmpty()) result.append(' ');
            result.append(word);
        }
        return result.toString();
    }

    private static List<Place> ranked(String key) {
        List<Place> all = new ArrayList<>(CITIES);
        all.addAll(LANDMARKS);
        return all.stream()
                .filter(place -> rank(place, key) < 3)
                // The sort is stable, so cities stay ahead of landmarks.
                .sorted(Comparator.comparingInt(place -> rank(place, key)))
                .toList();
    }

    private static int rank(Place place, String key) {
        int best = 3;
        for (String name : place.keys()) {
            if (name.equals(key)) return 0;
            if (name.startsWith(key)) best = Math.min(best, 1);
            else if (name.contains(" " + key)) best = Math.min(best, 2);
        }
        return best;
    }

    /** The city with this whole name, in any of its spellings. */
    static Place cityNamed(String name) {
        String key = key(name);
        return first(CITIES, city -> city.keys().contains(key));
    }

    private static Place first(
            List<Place> places, java.util.function.Predicate<Place> condition) {
        return places.stream().filter(condition).findFirst().orElse(null);
    }

    private static Place city(
            String name, String nameAr, double latitude, double longitude,
            String... aliases) {
        List<String> names = names(name, nameAr, aliases);
        return new Place(name, nameAr, name, false, latitude, longitude, keys(names), names);
    }

    private static Place landmark(
            String name, String nameAr, String city, double latitude,
            double longitude, String... aliases) {
        List<String> names = names(name, nameAr, aliases);
        return new Place(name, nameAr, city, true, latitude, longitude, keys(names), names);
    }

    private static List<String> names(String name, String nameAr, String... aliases) {
        List<String> names = new ArrayList<>(List.of(name, nameAr));
        names.addAll(Arrays.asList(aliases));
        return List.copyOf(names);
    }

    private static List<String> keys(List<String> names) {
        return names.stream().map(LibyanPlaces::key).distinct().toList();
    }

    /** Whether two suggestions are the same city: within 15 km of each other. */
    static boolean sameSpot(Map<String, Object> first, Map<String, Object> second) {
        Double latitude = number(second.get("latitude"));
        Double longitude = number(second.get("longitude"));
        if (latitude == null || longitude == null) return false;
        return meters(number(first.get("latitude")), number(first.get("longitude")),
                latitude, longitude) < 15_000;
    }

    private static double meters(Place place, double latitude, double longitude) {
        return meters(place.latitude(), place.longitude(), latitude, longitude);
    }

    static double meters(
            double fromLatitude, double fromLongitude, double latitude, double longitude) {
        double x = Math.toRadians(longitude - fromLongitude)
                * Math.cos(Math.toRadians((latitude + fromLatitude) / 2));
        double y = Math.toRadians(latitude - fromLatitude);
        return Math.sqrt(x * x + y * y) * 6_371_000;
    }

    private static boolean isArabic(String language) {
        return language != null && language.toLowerCase(Locale.ROOT).startsWith("ar");
    }

    private static boolean isBlank(Object value) {
        return value == null || value.toString().isBlank();
    }

    private static Double number(Object value) {
        return value instanceof Number number ? number.doubleValue() : null;
    }
}

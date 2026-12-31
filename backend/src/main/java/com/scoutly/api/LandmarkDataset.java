package com.scoutly.api;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.math.BigDecimal;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.time.DayOfWeek;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Collection;
import java.util.EnumMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.stereotype.Component;

/**
 * Bundled Libyan landmarks with freely licensed Wikimedia Commons photos,
 * where one exists.
 *
 * <p>They complete the landmark provider's answers: a provider landmark
 * without a photo takes one from here, landmarks the provider does not list
 * are added, and a landmark known to both is shown once.
 */
@Component
public class LandmarkDataset {
    static final String SOURCE = "scoutly_landmarks";
    private static final String RESOURCE = "/landmarks/libya_landmarks.json";
    private static final double CITY_AREA_METERS = 25_000;
    private static final double REGION_AREA_METERS = 60_000;
    /** Same name: how far apart two sources may place one landmark. */
    private static final double SAME_NAME_METERS = 5_000;
    private static final double SAME_REGION_METERS = 60_000;
    /** Similar name: the two points have to be practically the same spot. */
    private static final double SIMILAR_NAME_METERS = 600;

    private static final Set<String> CITY_WORDS = LibyanPlaces.CITIES.stream()
            .flatMap(city -> city.keys().stream()).collect(Collectors.toSet());

    /** One weekday; {@code opens} is null when only the closing time is known. */
    record Hours(LocalTime opens, LocalTime closes) {}

    /** Days that are not listed are closed. */
    record OpeningHours(Map<DayOfWeek, Hours> days, String source) {}

    /** How long a visit takes, and whether that is only the category's default. */
    record VisitDuration(int minutes, boolean estimated) {}

    /**
     * Our own estimates, used for a landmark without a sourced visit_minutes.
     * They are always marked as estimated.
     */
    static final Map<String, Integer> DEFAULT_VISIT_MINUTES = Map.of(
            "historical", 60,
            "natural", 90,
            "architecture", 30,
            "landmark", 30,
            "market", 45,
            "beach", 120);
    private static final int OTHER_VISIT_MINUTES = 45;

    static VisitDuration visitDuration(String category, Integer sourcedMinutes) {
        return sourcedMinutes != null ? new VisitDuration(sourcedMinutes, false)
                : new VisitDuration(DEFAULT_VISIT_MINUTES.getOrDefault(
                        category, OTHER_VISIT_MINUTES), true);
    }

    private record Photo(
            String url, String author, String license, String licenseUrl, String sourceUrl) {}

    private record Entry(
            String id, String name, String nameAr, String city, String cityAr,
            Double latitude, Double longitude, String precision, String category,
            String description, String descriptionAr, Set<String> keys,
            List<Set<String>> words, List<Photo> photos, List<String> sources,
            String verifiedAt, OpeningHours openingHours, Integer visitMinutes,
            BigDecimal entryFee) {
        boolean exactLocation() {
            return latitude != null && !"city".equals(precision);
        }

        boolean region() {
            return "area".equals(precision);
        }
    }

    /** The part of Libya a search covers; {@code null} means all of it. */
    record Area(
            String city, Double latitude, Double longitude,
            Double south, Double west, Double north, Double east) {}

    private final List<Entry> entries;
    /** Names of places the owner confirmed are closed, so no plan sends anyone there. */
    private final Set<String> closed;

    public LandmarkDataset() {
        JsonNode file = readFile();
        this.entries = readEntries(file);
        this.closed = new HashSet<>();
        file.path("closed").forEach(place -> place.path("names").forEach(
                name -> closed.add(LibyanPlaces.key(name.asText()))));
    }

    private LandmarkDataset(List<Entry> entries) {
        this.entries = entries;
        this.closed = Set.of();
    }

    static LandmarkDataset empty() {
        return new LandmarkDataset(List.of());
    }

    /**
     * {@code places} with missing photos filled in, one row per landmark, and
     * the landmarks of {@code area} that are not among them. Places that still
     * have no photo come last. A photo link that Wikimedia refuses is replaced
     * by a bundled photo or corrected.
     */
    List<Map<String, Object>> complete(
            Collection<Map<String, Object>> found, Area area, String category,
            boolean addMissing) {
        List<Map<String, Object>> places =
                found.stream().map(LandmarkDataset::withoutDrawing).toList();
        Set<String> shownPhotos = new HashSet<>();
        places.forEach(place -> {
            if (hasPhoto(place)) shownPhotos.add(photoFile(place.get("image_url")));
        });
        Map<String, Map<String, Object>> byEntry = new LinkedHashMap<>();
        List<Map<String, Object>> result = new ArrayList<>();
        for (Map<String, Object> source : places) {
            Entry entry = entryFor(source);
            Map<String, Object> place =
                    entry == null ? source : withEntry(source, entry, shownPhotos);
            Map<String, Object> listed = entry == null ? null : byEntry.get(entry.id());
            if (listed == null) {
                result.add(place);
                if (entry != null) byEntry.put(entry.id(), place);
            } else if (!hasPhoto(listed) && hasPhoto(place)) {
                result.set(result.indexOf(listed), place);
                byEntry.put(entry.id(), place);
            }
        }
        if (addMissing) {
            for (Entry entry : entries) {
                if (byEntry.containsKey(entry.id()) || !inArea(entry, area)
                        || !categoryMatches(category, entry.category())) {
                    continue;
                }
                Photo photo = unusedPhoto(entry, shownPhotos);
                // Its only photos are already shown for another landmark here.
                if (photo == null && !entry.photos().isEmpty()) continue;
                result.add(asPlace(entry, photo));
            }
        }
        List<Map<String, Object>> ordered = new ArrayList<>();
        result.stream().filter(LandmarkDataset::hasPhoto)
                .map(LandmarkDataset::withServedPhoto).forEach(ordered::add);
        result.stream().filter(place -> !hasPhoto(place)).forEach(ordered::add);
        return ordered;
    }

    /** The landmarks within {@code radiusMeters} of a point, for the itinerary planner. */
    List<ItineraryPlannerService.Place> locatedNear(
            double latitude, double longitude, int radiusMeters) {
        return entries.stream()
                .filter(entry -> "site".equals(entry.precision()) && entry.latitude() != null
                        && metersTo(entry, latitude, longitude) <= radiusMeters)
                .map(entry -> new ItineraryPlannerService.Place(
                        "guide-" + entry.id(), entry.name(), entry.nameAr(),
                        entry.latitude(), entry.longitude(), entry.category(),
                        entry.photos().isEmpty() ? null : entry.photos().getFirst().url(),
                        entry.sources(), entry.openingHours(), null, entry.visitMinutes(),
                        entry.entryFee(), entry.keys()))
                .toList();
    }

    /** Landmarks of the city, or near the point, that have only a rough position or none. */
    List<ItineraryPlannerService.Unlocated> unlocatedNear(
            String city, double latitude, double longitude, int radiusMeters) {
        String key = LibyanPlaces.key(city);
        return entries.stream()
                .filter(entry -> !"site".equals(entry.precision()) || entry.latitude() == null)
                .filter(entry -> key.equals(LibyanPlaces.key(entry.city()))
                        || entry.latitude() != null
                                && metersTo(entry, latitude, longitude) <= radiusMeters)
                .map(entry -> new ItineraryPlannerService.Unlocated(
                        "guide-" + entry.id(), entry.name(), entry.nameAr()))
                .toList();
    }

    /** Whether a stored provider landmark is one of the bundled ones, or is closed. */
    boolean coversOrCloses(Map<String, Object> place) {
        return entryFor(place) != null || closed.contains(
                LibyanPlaces.key(Objects.toString(place.get("name"), "")));
    }

    /**
     * Whether only the map knows this place: it has no photo and no article,
     * and is not one of the bundled landmarks. Lists and plans leave it out.
     */
    boolean isUnknown(Map<String, Object> place) {
        return "opentripmap".equals(place.get("source_provider")) && !hasPhoto(place)
                && Objects.toString(place.get("wikipedia_url"), "").isBlank()
                && entryFor(place) == null;
    }

    /** The landmark with exactly this name in Arabic or English. */
    LibyanPlaces.Place named(String text) {
        String key = LibyanPlaces.key(text);
        if (key.length() < 2) return null;
        return entries.stream().filter(entry -> entry.keys().contains(key))
                .findFirst().map(LandmarkDataset::asKnownPlace).orElse(null);
    }

    /** The landmark whose name contains this text, such as "قلعة سب". */
    LibyanPlaces.Place guess(String text) {
        LibyanPlaces.Place exact = named(text);
        if (exact != null) return exact;
        String key = LibyanPlaces.key(text);
        if (key.length() < 3) return null;
        return entries.stream().filter(entry -> nameContains(entry, key))
                .findFirst().map(LandmarkDataset::asKnownPlace).orElse(null);
    }

    /** Autocomplete rows for landmarks by part of their name. */
    List<Map<String, Object>> suggest(String text, String language, int limit) {
        String key = LibyanPlaces.key(text);
        if (key.length() < 2) return List.of();
        boolean arabic = language != null && language.toLowerCase().startsWith("ar");
        return entries.stream().filter(entry -> nameContains(entry, key)).limit(limit)
                .map(entry -> {
                    Map<String, Object> row = new LinkedHashMap<>();
                    row.put("label", arabic ? entry.nameAr() : entry.name());
                    row.put("city", arabic ? entry.cityAr() : entry.city());
                    row.put("country", arabic ? "ليبيا" : LibyaScope.COUNTRY_NAME);
                    row.put("country_code", LibyaScope.COUNTRY_CODE);
                    row.put("result_type", "landmark");
                    if (entry.latitude() != null) {
                        row.put("latitude", entry.latitude());
                        row.put("longitude", entry.longitude());
                    }
                    return row;
                }).toList();
    }

    /**
     * What is known about the landmarks that a text or a city names, exact
     * names first. A missing fact is null.
     */
    List<Fact> facts(String query, String city, int limit) {
        String key = LibyanPlaces.key(query);
        LibyanPlaces.Place known = LibyanPlaces.resolve(city);
        String cityKey = LibyanPlaces.key(known == null ? city : known.city());
        if (key.isEmpty() && cityKey.isEmpty()) return List.of();
        return entries.stream()
                .filter(entry -> cityKey.isEmpty()
                        || cityKey.equals(LibyanPlaces.key(entry.city())))
                .filter(entry -> key.isEmpty() || key.length() > 1 && (nameContains(entry, key)
                        || entry.keys().stream().anyMatch(name ->
                                (" " + key + " ").contains(" " + name + " "))))
                .sorted(java.util.Comparator.comparing(entry -> !entry.keys().contains(key)))
                .limit(limit)
                .map(entry -> new Fact(entry.name(), entry.nameAr(),
                        entry.city().isEmpty() ? LibyaScope.COUNTRY_NAME
                                : entry.city() + ", " + LibyaScope.COUNTRY_NAME,
                        entry.category(), entry.description(), hoursText(entry.openingHours()),
                        entry.entryFee(), entry.sources(), entry.keys()))
                .toList();
    }

    record Fact(
            String name, String nameAr, String location, String category, String description,
            String openingHours, BigDecimal entryFee, List<String> sources, Set<String> keys) {}

    /** Such as "Friday: until 13:00 (opening time unknown); closed on other days". */
    private static String hoursText(OpeningHours hours) {
        if (hours == null) return null;
        Set<Hours> different = new HashSet<>(hours.days().values());
        if (hours.days().size() == 7 && different.size() == 1) {
            return "Every day: " + hoursText(different.iterator().next());
        }
        StringBuilder text = new StringBuilder();
        for (DayOfWeek day : DayOfWeek.values()) {
            Hours today = hours.days().get(day);
            if (today == null) continue;
            text.append(day.getDisplayName(java.time.format.TextStyle.FULL, Locale.ENGLISH))
                    .append(": ").append(hoursText(today)).append("; ");
        }
        return hours.days().size() == 7 ? text.substring(0, text.length() - 2)
                : text + "closed on other days";
    }

    private static String hoursText(Hours hours) {
        String closes = LocalTime.MAX.equals(hours.closes()) ? "24:00"
                : hours.closes() == null ? null : hours.closes().toString();
        if (hours.opens() == null) {
            return closes == null ? "open, times unknown"
                    : "until " + closes + " (opening time unknown)";
        }
        return closes == null ? "from " + hours.opens() + " (closing time unknown)"
                : hours.opens() + "-" + closes;
    }

    /** Every accepted name of the landmark with this name, or none. */
    Set<String> namesOf(String text) {
        LibyanPlaces.Place place = named(text);
        return place == null ? Set.of() : new HashSet<>(place.keys());
    }

    private static boolean nameContains(Entry entry, String key) {
        return entry.keys().stream().anyMatch(name ->
                name.startsWith(key) || name.contains(" " + key));
    }

    private static LibyanPlaces.Place asKnownPlace(Entry entry) {
        return new LibyanPlaces.Place(entry.name(), entry.nameAr(), entry.city(), true,
                entry.latitude() == null ? Double.NaN : entry.latitude(),
                entry.longitude() == null ? Double.NaN : entry.longitude(),
                List.copyOf(entry.keys()));
    }

    // Matching ----------------------------------------------------------------

    /** The bundled landmark this place is, or null. */
    private Entry entryFor(Map<String, Object> place) {
        Set<String> names = new LinkedHashSet<>();
        for (String field : new String[] {"name", "name_en", "name_ar"}) {
            String key = LibyanPlaces.key(Objects.toString(place.get(field), ""));
            if (key.length() > 1) names.add(key);
        }
        if (names.isEmpty()) return null;
        Double latitude = coordinate(place.get("latitude"));
        Double longitude = coordinate(place.get("longitude"));
        boolean located = latitude != null && longitude != null
                && !(latitude == 0 && longitude == 0);
        String city = LibyanPlaces.key(Objects.toString(place.get("city"), ""));

        for (Entry entry : entries) {
            if (names.stream().noneMatch(entry.keys()::contains)) continue;
            if (located && entry.latitude() != null) {
                double allowed = entry.region() || "city".equals(entry.precision())
                        ? SAME_REGION_METERS : SAME_NAME_METERS;
                if (metersTo(entry, latitude, longitude) <= allowed) return entry;
            } else if (city.isEmpty() || city.equals(LibyanPlaces.key(entry.city()))) {
                return entry;
            }
        }
        if (!located) return null;
        List<Set<String>> words = null;
        Entry nearest = null;
        double best = SIMILAR_NAME_METERS;
        for (Entry entry : entries) {
            if (!entry.exactLocation() || entry.region()) continue;
            double distance = metersTo(entry, latitude, longitude);
            if (distance > best) continue;
            if (words == null) words = names.stream().map(LandmarkDataset::words).toList();
            if (words.stream().anyMatch(name ->
                    entry.words().stream().anyMatch(other -> similar(name, other)))) {
                nearest = entry;
                best = distance;
            }
        }
        return nearest;
    }

    /** The words that tell a landmark from others, in one spelling. */
    private static Set<String> words(String key) {
        Set<String> all = new LinkedHashSet<>();
        for (String word : key.split(" ")) {
            String common = switch (word) {
                case "of", "in", "at", "and", "de", "s", "ancient", "old", "town", "ruins",
                        "archaeological", "site", "قديمه", "قديم", "اثريه", "اثري", "في" -> "";
                case "qasr", "ksar", "kasr", "fort", "fortress", "castle", "قصر", "قلعه" -> "castle";
                case "masjid", "jami", "jamaa", "mosque", "مسجد", "جامع" -> "mosque";
                case "theater", "theatre" -> "theatre";
                default -> word;
            };
            if (!common.isEmpty()) all.add(common);
        }
        Set<String> withoutCity = new LinkedHashSet<>(all);
        withoutCity.removeAll(CITY_WORDS);
        // "Tripoli Tower" must not become just "tower".
        return withoutCity.size() > 1 ? withoutCity : all;
    }

    private static boolean similar(Set<String> first, Set<String> second) {
        if (first.isEmpty() || first.size() != second.size()) return false;
        List<String> left = new ArrayList<>(second);
        for (String word : first) {
            String match = left.stream().filter(other -> sameWord(word, other))
                    .findFirst().orElse(null);
            if (match == null) return false;
            left.remove(match);
        }
        return true;
    }

    /** Equal, or one letter apart: "gurgi" and "gurji". */
    private static boolean sameWord(String first, String second) {
        if (first.equals(second)) return true;
        int longest = Math.max(first.length(), second.length());
        if (longest < 5 || Math.abs(first.length() - second.length()) > 1) return false;
        int start = 0;
        int shortest = Math.min(first.length(), second.length());
        while (start < shortest && first.charAt(start) == second.charAt(start)) start++;
        int end = 0;
        while (end < shortest - start && first.charAt(first.length() - 1 - end)
                == second.charAt(second.length() - 1 - end)) {
            end++;
        }
        return longest - start - end <= 1;
    }

    private static boolean inArea(Entry entry, Area area) {
        if (area == null) return true;
        if (area.south() != null && area.west() != null
                && area.north() != null && area.east() != null) {
            return entry.exactLocation()
                    && entry.latitude() >= area.south() && entry.latitude() <= area.north()
                    && entry.longitude() >= area.west() && entry.longitude() <= area.east();
        }
        String city = LibyanPlaces.key(Objects.toString(area.city(), ""));
        if (!city.isEmpty() && city.equals(LibyanPlaces.key(entry.city()))) return true;
        return area.latitude() != null && area.longitude() != null && entry.latitude() != null
                && metersTo(entry, area.latitude(), area.longitude())
                        <= (entry.region() ? REGION_AREA_METERS : CITY_AREA_METERS);
    }

    private static boolean categoryMatches(String wanted, String actual) {
        // The app has no filter of its own for markets: they stay among the landmarks.
        return wanted == null || wanted.isBlank() || wanted.equalsIgnoreCase(actual)
                || "landmark".equalsIgnoreCase(wanted) && "market".equals(actual);
    }

    private static double metersTo(Entry entry, double latitude, double longitude) {
        return LibyanPlaces.meters(entry.latitude(), entry.longitude(), latitude, longitude);
    }

    // Rows --------------------------------------------------------------------

    private static Map<String, Object> withEntry(
            Map<String, Object> source, Entry entry, Set<String> shownPhotos) {
        Map<String, Object> place = new LinkedHashMap<>(source);
        putIfBlank(place, "name_ar", entry.nameAr());
        putIfBlank(place, "description", entry.description());
        putIfBlank(place, "description_ar", entry.descriptionAr());
        if (!hasPhoto(place) || WikimediaPhotos.isRefused(place.get("image_url").toString())) {
            Photo photo = unusedPhoto(entry, shownPhotos);
            if (photo != null) putPhoto(place, photo);
        }
        return place;
    }

    private static Map<String, Object> asPlace(Entry entry, Photo photo) {
        Map<String, Object> place = new LinkedHashMap<>();
        place.put("id", "guide-" + entry.id());
        place.put("name", entry.name());
        place.put("name_en", entry.name());
        place.put("name_ar", entry.nameAr());
        place.put("city", entry.city());
        place.put("city_ar", entry.cityAr());
        place.put("country", LibyaScope.COUNTRY_NAME);
        place.put("country_ar", "ليبيا");
        place.put("location", entry.city().isEmpty() ? LibyaScope.COUNTRY_NAME
                : entry.city() + ", " + LibyaScope.COUNTRY_NAME);
        place.put("description", entry.description());
        place.put("description_ar", entry.descriptionAr());
        place.put("category", entry.category());
        place.put("category_tag", entry.category());
        place.put("rating", 0);
        place.put("review_count", 0);
        place.put("visit_count", 0);
        place.put("country_visit_count", 0);
        // A city's centre is not the landmark's position, so it is not shown.
        place.put("latitude", entry.exactLocation() ? entry.latitude() : null);
        place.put("longitude", entry.exactLocation() ? entry.longitude() : null);
        place.put("tags", List.of(entry.category()));
        place.put("entry_fee", entry.entryFee());
        place.put("source_provider", SOURCE);
        // OpenStreetMap's licence requires its credit.
        place.put("source_attribution", entry.sources().stream()
                .anyMatch(source -> source.startsWith("https://www.openstreetmap.org/"))
                ? "© OpenStreetMap contributors (ODbL)"
                : "Wikimedia Commons · Wikipedia · Wikidata");
        place.put("sources", entry.sources());
        place.put("verified_at", entry.verifiedAt());
        if (photo == null) place.put("image_url", null);
        else putPhoto(place, photo);
        return place;
    }

    private static void putPhoto(Map<String, Object> place, Photo photo) {
        String author = photo.author() == null ? "Wikimedia Commons" : photo.author();
        place.put("image_url", photo.url());
        place.put("image_credit", author + " · " + photo.license());
        place.put("image_license_url", photo.licenseUrl());
        place.put("image_source_url", photo.sourceUrl());
        place.put("image_attribution", author + " · " + photo.license()
                + " · Wikimedia Commons");
    }

    private static Photo unusedPhoto(Entry entry, Set<String> shownPhotos) {
        Photo photo = entry.photos().stream()
                .filter(item -> !shownPhotos.contains(photoFile(item.url())))
                .findFirst().orElse(null);
        if (photo != null) shownPhotos.add(photoFile(photo.url()));
        return photo;
    }

    /** The Commons file name behind an original, a thumbnail or a file link. */
    static String photoFile(Object url) {
        String path = Objects.toString(url, "").split("[?#]", 2)[0];
        String[] parts = path.split("/");
        String file = path.contains("/thumb/") && parts.length > 1
                ? parts[parts.length - 2] : parts[parts.length - 1];
        try {
            file = URLDecoder.decode(file.replace("+", "%2B"), StandardCharsets.UTF_8);
        } catch (IllegalArgumentException ignored) {
            // Not percent-encoded; compared as it is.
        }
        return file.replaceFirst("(?i)^file:", "").replace('_', ' ');
    }

    /** An SVG is a map, flag or diagram, never a photo of the landmark. */
    private static Map<String, Object> withoutDrawing(Map<String, Object> source) {
        if (!photoFile(source.get("image_url")).toLowerCase(Locale.ROOT).endsWith(".svg")) {
            return source;
        }
        Map<String, Object> place = new LinkedHashMap<>(source);
        place.put("image_url", null);
        return place;
    }

    private static Map<String, Object> withServedPhoto(Map<String, Object> source) {
        String url = source.get("image_url").toString();
        if (!WikimediaPhotos.isRefused(url)) return source;
        Map<String, Object> place = new LinkedHashMap<>(source);
        place.put("image_url", WikimediaPhotos.served(url));
        return place;
    }

    static boolean hasPhoto(Map<String, Object> place) {
        Object url = place.get("image_url");
        return url != null && !url.toString().isBlank();
    }

    private static void putIfBlank(Map<String, Object> place, String field, String value) {
        Object current = place.get(field);
        if (current == null || current.toString().isBlank()) place.put(field, value);
    }

    private static Double coordinate(Object value) {
        return value instanceof Number number ? number.doubleValue() : null;
    }

    // Loading -----------------------------------------------------------------

    private static JsonNode readFile() {
        try (InputStream input = LandmarkDataset.class.getResourceAsStream(RESOURCE)) {
            if (input == null) throw new IllegalStateException(RESOURCE + " is missing");
            return new ObjectMapper().readTree(input);
        } catch (IOException exception) {
            throw new UncheckedIOException(exception);
        }
    }

    private static List<Entry> readEntries(JsonNode file) {
        List<Entry> entries = new ArrayList<>();
        for (JsonNode row : file.get("landmarks")) {
            Set<String> keys = new LinkedHashSet<>();
            keys.add(LibyanPlaces.key(row.get("name").asText()));
            keys.add(LibyanPlaces.key(row.get("name_ar").asText()));
            row.get("aliases").forEach(alias -> keys.add(LibyanPlaces.key(alias.asText())));
            List<Photo> photos = new ArrayList<>();
            row.get("photos").forEach(photo -> photos.add(new Photo(
                    text(photo, "url"), text(photo, "author"), text(photo, "license"),
                    text(photo, "license_url"), text(photo, "source_url"))));
            entries.add(new Entry(
                    text(row, "id"), text(row, "name"), text(row, "name_ar"),
                    text(row, "city"), text(row, "city_ar"),
                    coordinate(row, "latitude"), coordinate(row, "longitude"),
                    text(row, "precision"), text(row, "category"),
                    text(row, "description"), text(row, "description_ar"),
                    Set.copyOf(keys), keys.stream().map(LandmarkDataset::words).toList(),
                    List.copyOf(photos), sources(row), text(row, "verified_at"),
                    openingHours(row.get("opening_hours")),
                    row.hasNonNull("visit_minutes") ? row.get("visit_minutes").asInt() : null,
                    row.hasNonNull("entry_fee") ? row.get("entry_fee").decimalValue() : null));
        }
        return List.copyOf(entries);
    }

    private static List<String> sources(JsonNode row) {
        List<String> sources = new ArrayList<>();
        row.path("sources").forEach(source -> sources.add(source.asText()));
        return List.copyOf(sources);
    }

    static OpeningHours openingHours(JsonNode node) {
        if (node == null || node.isNull()) return null;
        Map<DayOfWeek, Hours> days = new EnumMap<>(DayOfWeek.class);
        for (DayOfWeek day : DayOfWeek.values()) {
            JsonNode hours = node.path("days").get(
                    day.name().substring(0, 3).toLowerCase(Locale.ROOT));
            if (hours == null) continue;
            days.put(day, new Hours(time(text(hours, "opens")), time(text(hours, "closes"))));
        }
        return new OpeningHours(Map.copyOf(days), text(node, "source"));
    }

    private static LocalTime time(String value) {
        if (value == null) return null;
        return "24:00".equals(value) ? LocalTime.MAX : LocalTime.parse(value);
    }

    private static String text(JsonNode row, String field) {
        JsonNode value = row.get(field);
        return value == null || value.isNull() ? null : value.asText();
    }

    private static Double coordinate(JsonNode row, String field) {
        JsonNode value = row.get(field);
        return value == null || value.isNull() ? null : value.asDouble();
    }
}

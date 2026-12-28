package com.scoutly.api;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.time.LocalDate;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.time.format.DateTimeParseException;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import java.util.function.Supplier;

import com.fasterxml.jackson.databind.JsonNode;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.server.ResponseStatusException;

/**
 * Tools Scoutly AI can call while chatting: search the real partner
 * inventory (flights, hotels, cars) and propose a travel package made only
 * of options those searches returned. Every price is calculated here with
 * the booking rules; the model never supplies a price or a total.
 */
@Service
public class ZenTravelTools {
    private static final Logger LOG = LoggerFactory.getLogger(ZenTravelTools.class);
    private static final com.fasterxml.jackson.databind.ObjectMapper JSON =
            new com.fasterxml.jackson.databind.ObjectMapper();
    static final int MAX_TOOL_CALLS = 8;
    static final int MAX_RESULTS = 5;
    static final long PACKAGE_TTL_MINUTES = 30;
    static final String CURRENCY = "USD";

    private final PartnerController partners;
    private final ApiController bookings;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate transaction;
    private final BigDecimal visaFee;
    private final ItineraryService itineraries;
    private final LandmarkDataset landmarks;

    @Autowired
    public ZenTravelTools(
            PartnerController partners,
            ApiController bookings,
            JdbcTemplate jdbc,
            ObjectProvider<PlatformTransactionManager> transactionManagers,
            ItineraryService itineraries,
            LandmarkDataset landmarks,
            @Value("${package.visa.libya.fee:}") String visaFee) {
        this(partners, bookings, jdbc,
                transactionManagers.getIfAvailable() == null
                        ? null : new TransactionTemplate(transactionManagers.getIfAvailable()),
                parseFee(visaFee), itineraries, landmarks);
    }

    ZenTravelTools(
            PartnerController partners,
            ApiController bookings,
            JdbcTemplate jdbc,
            TransactionTemplate transaction,
            BigDecimal visaFee) {
        this(partners, bookings, jdbc, transaction, visaFee, null, new LandmarkDataset());
    }

    ZenTravelTools(
            PartnerController partners,
            ApiController bookings,
            JdbcTemplate jdbc,
            TransactionTemplate transaction,
            BigDecimal visaFee,
            ItineraryService itineraries,
            LandmarkDataset landmarks) {
        this.partners = partners;
        this.bookings = bookings;
        this.jdbc = jdbc;
        this.transaction = transaction;
        this.visaFee = visaFee;
        this.itineraries = itineraries;
        this.landmarks = landmarks;
    }

    static BigDecimal parseFee(String raw) {
        if (raw == null || raw.isBlank()) return null;
        try {
            BigDecimal fee = new BigDecimal(raw.trim()).setScale(2, RoundingMode.HALF_UP);
            return fee.signum() < 0 ? null : fee;
        } catch (NumberFormatException exception) {
            LOG.warn("Ignoring invalid package.visa.libya.fee value");
            return null;
        }
    }

    /** The configured Libyan visa assistance fee in USD, or null when not set. */
    public BigDecimal visaFee() {
        return visaFee;
    }

    public Session session(long userId, String language) {
        return session(userId, language, null);
    }

    /** location is the device's (latitude, longitude) when the user shared it, or null. */
    public Session session(long userId, String language, double[] location) {
        return new Session(userId, "ar".equals(language), location);
    }

    /** One option a search returned in this reply. */
    record Offer(String ref, String type, String summary, BigDecimal price,
                 Map<String, Object> details) {}

    /** Tools for one chat reply: remembers what the searches returned. */
    public final class Session implements GoogleGeminiChatService.ToolHandler {
        private final long userId;
        private final boolean arabic;
        private final Map<String, Offer> offers = new LinkedHashMap<>();
        private int calls;
        private final double[] location;
        private Map<String, Object> proposed;
        private Map<String, Object> itinerary;
        private final java.util.Set<BigDecimal> knownAmounts = new java.util.HashSet<>();

        private Session(long userId, boolean arabic, double[] location) {
            this.location = location;
            this.userId = userId;
            this.arabic = arabic;
        }

        public Map<String, Object> proposedPackage() {
            return proposed;
        }

        /** The last plan of this reply that has stops, or null. */
        public Map<String, Object> plannedItinerary() {
            return itinerary;
        }

        @Override
        public boolean producedResult() {
            return proposed != null || itinerary != null;
        }

        @Override
        public List<Map<String, Object>> declarations() {
            return DECLARATIONS;
        }

        @Override
        public Map<String, Object> call(String name, JsonNode arguments) {
            if (++calls > MAX_TOOL_CALLS) {
                return Map.of("error", "Tool call limit reached for this reply. "
                        + "Answer with what you have.");
            }
            JsonNode args = arguments == null ? com.fasterxml.jackson.databind.node
                    .JsonNodeFactory.instance.objectNode() : arguments;
            return switch (name) {
                case "search_flights" -> asUser(() -> searchFlights(args));
                case "search_hotels" -> asUser(() -> searchHotels(args));
                case "search_cars" -> asUser(() -> searchCars(args));
                case "propose_package" -> proposePackage(args);
                case "lookup_attractions" -> asUser(() -> lookupAttractions(args));
                case "plan_itinerary" -> planItinerary(args);
                default -> Map.of("error", "Unknown tool " + name);
            };
        }

        /** The same planner as the endpoint; the model only gets what it has to explain. */
        private Map<String, Object> planItinerary(JsonNode args) {
            if (itineraries == null) return Map.of("error", "The planner is unavailable.");
            Map<String, Object> input = JSON.convertValue(args,
                    new com.fasterxml.jackson.core.type.TypeReference<>() {});
            // Coordinates come from the device, never from the model.
            input.remove("start_latitude");
            // The model may fill in an empty list that the user never asked for.
            if (input.get("interests") instanceof List<?> none && none.isEmpty()) {
                input.remove("interests");
            }
            input.remove("start_longitude");
            if (location != null) {
                input.put("start_latitude", location[0]);
                input.put("start_longitude", location[1]);
            }
            Map<String, Object> plan = itineraries.plan(
                    asUser(() -> itineraries.prepare(userId, input)));
            itinerary = "empty".equals(plan.get("status")) ? null : plan;
            Map<?, ?> totals = (Map<?, ?>) plan.get("totals");
            if (totals.get("known_entry_fees") instanceof BigDecimal fees) {
                knownAmounts.add(normalize(fees));
            }
            return itineraryView(plan);
        }

        private Map<String, Object> itineraryView(Map<String, Object> plan) {
            String language = arabic ? "ar" : "en";
            List<Map<String, Object>> days = new ArrayList<>();
            for (Object rawDay : list(plan.get("days"))) {
                Map<?, ?> day = (Map<?, ?>) rawDay;
                List<Map<String, Object>> stops = new ArrayList<>();
                for (Object rawStop : list(day.get("stops"))) {
                    Map<?, ?> stop = (Map<?, ?>) rawStop;
                    if (stop.get("entry_fee") instanceof BigDecimal fee) {
                        knownAmounts.add(normalize(fee));
                    }
                    Map<String, Object> view = new LinkedHashMap<>();
                    view.put("name", stop.get(arabic ? "name_ar" : "name"));
                    for (String key : List.of("arrival", "visit_start", "departure",
                            "travel_minutes", "travel_km", "category", "hours_status")) {
                        view.put(key, stop.get(key));
                    }
                    view.put("opening_hours", blankToUnknown(stop.get("opening_hours_text")));
                    view.put("entry_fee", blankToUnknown(stop.get("entry_fee")));
                    view.put("reason", ((Map<?, ?>) stop.get("reason")).get(language));
                    stops.add(view);
                }
                Map<String, Object> view = new LinkedHashMap<>();
                view.put("day", day.get("day"));
                view.put("date", day.get("date"));
                view.put("stops", stops);
                view.put("totals", day.get("totals"));
                days.add(view);
            }
            Map<String, Object> view = new LinkedHashMap<>();
            view.put("status", plan.get("status"));
            view.put("city", plan.get(arabic ? "city_ar" : "city"));
            view.put("preferences", plan.get("preferences"));
            view.put("travel_times", plan.get("travel_source"));
            view.put("days", days);
            for (String key : List.of("dropped", "not_scheduled")) {
                view.put(key, list(plan.get(key)).stream().map(raw -> {
                    Map<?, ?> place = (Map<?, ?>) raw;
                    return place.get(arabic ? "name_ar" : "name") + ": "
                            + ((Map<?, ?>) place.get("reason")).get(language);
                }).limit(10).toList());
            }
            view.put("warnings", list(plan.get("warnings")).stream().map(raw ->
                    ((Map<?, ?>) ((Map<?, ?>) raw).get("message")).get(language)).toList());
            view.put("note", itinerary == null
                    ? "No usable plan. Say so, give the reason from the warnings and suggest "
                            + "another city, day length or interests. Do not write your own plan."
                    : "The app shows this plan as a card. Explain it briefly with its warnings. "
                            + "Do not add, remove or reorder places and do not change times.");
            return view;
        }

        /**
         * Facts about Libyan attractions from tourist_monuments and the bundled
         * landmarks. A landmark in both is listed once, and one source fills in
         * what the other does not know.
         */
        private Map<String, Object> lookupAttractions(JsonNode args) {
            String query = text(args, "query");
            String city = text(args, "city");
            if (query.length() > 100 || city.length() > 100) {
                return Map.of("error", "query and city must be at most 100 characters");
            }
            if (query.isBlank() && city.isBlank()) {
                return Map.of("error", "Give a query (attraction name) or a city");
            }
            String nameLike = "%" + likeEscape(query.toLowerCase(Locale.ROOT)) + "%";
            String cityLike = "%" + likeEscape(city.toLowerCase(Locale.ROOT)) + "%";
            List<Map<String, Object>> rows = jdbc.queryForList("""
                    SELECT title, name_ar, location, category, description,
                           working_hours, best_time_to_visit, entry_fee
                    FROM tourist_monuments
                    WHERE is_active = TRUE
                      AND (? = '' OR LOWER(title) LIKE ? ESCAPE '\\'
                           OR LOWER(name_ar) LIKE ? ESCAPE '\\')
                      AND (? = '' OR LOWER(location) LIKE ? ESCAPE '\\')
                    ORDER BY sort_order, title
                    LIMIT 5
                    """, query, nameLike, nameLike, city, cityLike);
            List<LandmarkDataset.Fact> facts =
                    new ArrayList<>(landmarks.facts(query, city, MAX_RESULTS));
            List<Map<String, Object>> found = new ArrayList<>();
            for (Map<String, Object> row : rows) {
                LandmarkDataset.Fact fact = facts.stream().filter(known ->
                        known.keys().contains(LibyanPlaces.key(str(row.get("title"))))
                                || known.keys().contains(LibyanPlaces.key(str(row.get("name_ar")))))
                        .findFirst().orElse(null);
                if (fact != null) facts.remove(fact);
                Map<String, Object> view = new LinkedHashMap<>();
                view.put("name", row.get("title"));
                view.put("name_ar", row.get("name_ar"));
                view.put("location", row.get("location"));
                view.put("category", row.get("category"));
                view.put("description", clip(String.valueOf(row.get("description")), 600));
                Object hours = blankToUnknown(row.get("working_hours"));
                view.put("opening_hours", "unknown".equals(hours) && fact != null
                        ? blankToUnknown(fact.openingHours()) : hours);
                view.put("best_time_to_visit", blankToUnknown(row.get("best_time_to_visit")));
                Object fee = row.get("entry_fee");
                if (fee == null && fact != null) fee = fact.entryFee();
                if (fee instanceof BigDecimal amount) knownAmounts.add(normalize(amount));
                view.put("entry_fee", fee == null ? "unknown" : fee);
                found.add(view);
            }
            for (LandmarkDataset.Fact fact : facts) {
                if (found.size() >= MAX_RESULTS) break;
                Map<String, Object> view = new LinkedHashMap<>();
                view.put("name", fact.name());
                view.put("name_ar", fact.nameAr());
                view.put("location", fact.location());
                view.put("category", fact.category());
                view.put("description", blankToUnknown(fact.description()));
                view.put("opening_hours", blankToUnknown(fact.openingHours()));
                view.put("best_time_to_visit", "unknown");
                if (fact.entryFee() != null) knownAmounts.add(normalize(fact.entryFee()));
                view.put("entry_fee", blankToUnknown(fact.entryFee()));
                view.put("sources", fact.sources());
                found.add(view);
            }
            Map<String, Object> result = new LinkedHashMap<>();
            result.put("attractions", found);
            result.put("note", found.isEmpty()
                    ? "No matching attraction in Scoutly's catalog. Do not state hours or fees."
                    : "Use only these facts. 'unknown' means not verified: say so.");
            return result;
        }

        @Override
        public String reviewReply(String replyText) {
            // A plan without known fees has no amount at all to quote.
            List<BigDecimal> unverified = unverifiedAmounts(
                    replyText, knownAmounts(), itinerary != null);
            if (unverified.isEmpty()) return null;
            return arabic
                    ? "\n\n⚠️ تنبيه من Scoutly: بعض المبالغ في هذا الرد لم تأتِ من نتائج البحث، "
                            + "فاعتبرها تقديرية. الأسعار المعتمدة هي الظاهرة في البطاقة وعند الدفع."
                    : "\n\n⚠️ Scoutly note: some amounts in this reply did not come from search "
                            + "results, so treat them as estimates. The binding prices are the ones "
                            + "shown on the card and at checkout.";
        }

        private java.util.Set<BigDecimal> knownAmounts() {
            java.util.Set<BigDecimal> known = new java.util.HashSet<>(knownAmounts);
            for (Offer offer : offers.values()) {
                if (offer.price() != null) known.add(normalize(offer.price()));
            }
            if (visaFee != null) known.add(normalize(visaFee));
            if (proposed != null && proposed.get("total") instanceof BigDecimal total) {
                known.add(normalize(total));
            }
            return known;
        }

        private Map<String, Object> searchFlights(JsonNode args) {
            String origin = upper(args, "origin");
            String destination = upper(args, "destination");
            LocalDate depart = futureDate(args, "depart_date");
            String returnDate = text(args, "return_date");
            int passengers = integer(args, "passengers", 1);
            String cabin = cabin(text(args, "cabin"));
            Map<String, Object> result = partners.searchFlights(
                    origin, destination, depart.toString(),
                    returnDate.isBlank() ? null : returnDate, passengers, cabin);
            List<Map<String, Object>> found = new ArrayList<>();
            for (Object raw : list(result.get("flights"))) {
                if (found.size() >= MAX_RESULTS) break;
                if (!(raw instanceof Map<?, ?> flight)) continue;
                Long listingId = listingId(flight);
                if (listingId == null) continue;
                BigDecimal price;
                try {
                    price = bookings.quoteFlight(listingId, cabin, passengers);
                } catch (ResponseStatusException exception) {
                    continue; // sold out or no longer bookable
                }
                Map<String, Object> details = new LinkedHashMap<>();
                details.put("listing_id", listingId);
                details.put("seat_class", cabin);
                details.put("passengers", passengers);
                details.put("airline", str(flight.get("airline")));
                details.put("flight_number", str(flight.get("flight_number")));
                details.put("origin_code", str(flight.get("origin_code")));
                details.put("origin_city", str(flight.get("origin_city")));
                details.put("destination_code", str(flight.get("destination_code")));
                details.put("destination_city", str(flight.get("destination_city")));
                details.put("departure_time", str(flight.get("departure_time")));
                details.put("arrival_time", str(flight.get("arrival_time")));
                String summary = details.get("airline") + " " + details.get("flight_number")
                        + " · " + details.get("origin_code") + " → " + details.get("destination_code")
                        + " · " + details.get("departure_time").toString().replace('T', ' ');
                Offer offer = remember("flight", summary, price, details);
                found.add(modelView(offer));
            }
            return searchResult(found, "flights");
        }

        private Map<String, Object> searchHotels(JsonNode args) {
            String destination = required(args, "destination");
            LocalDate checkIn = futureDate(args, "check_in");
            LocalDate checkOut = date(args, "check_out");
            if (!checkOut.isAfter(checkIn)) throw invalid("check_out must be after check_in");
            int guests = integer(args, "guests", 1);
            BigDecimal budget = decimalOrNull(args, "budget");
            Map<String, Object> result = partners.searchHotelsEndpoint(
                    destination, checkIn.toString(), checkOut.toString(), 1, guests, CURRENCY,
                    null, null, null, null, null, null, null, null, null, null, null);
            List<Map<String, Object>> found = new ArrayList<>();
            for (Object raw : list(result.get("hotels"))) {
                if (found.size() >= MAX_RESULTS) break;
                if (!(raw instanceof Map<?, ?> hotel)) continue;
                Long listingId = listingId(hotel);
                if (listingId == null || availableUnits(hotel, "available_rooms") == 0) continue;
                BigDecimal price;
                try {
                    price = bookings.quotePartnerListing(
                            listingId, "hotel", at(checkIn, 14), at(checkOut, 12));
                } catch (ResponseStatusException exception) {
                    continue;
                }
                if (budget != null && price.compareTo(budget) > 0) continue;
                String name = firstText(hotel.get("name"), hotel.get("title"));
                Map<String, Object> details = new LinkedHashMap<>();
                details.put("listing_id", listingId);
                details.put("name", name);
                details.put("city", str(hotel.get("city")));
                details.put("check_in", checkIn.toString());
                details.put("check_out", checkOut.toString());
                details.put("nights", ChronoUnit.DAYS.between(checkIn, checkOut));
                details.put("guests", guests);
                details.put("rooms", 1);
                details.put("image_url", hotel.get("image_url"));
                String summary = name + " · " + details.get("city") + " · "
                        + checkIn + " → " + checkOut;
                found.add(modelView(remember("hotel", summary, price, details)));
            }
            return searchResult(found, "hotels");
        }

        private Map<String, Object> searchCars(JsonNode args) {
            String location = required(args, "pickup_location");
            LocalDate pickup = futureDate(args, "pickup_date");
            LocalDate dropoff = date(args, "dropoff_date");
            if (!dropoff.isAfter(pickup)) throw invalid("dropoff_date must be after pickup_date");
            Map<String, Object> result = partners.publicInventory("car", location);
            List<Map<String, Object>> found = new ArrayList<>();
            for (Object raw : list(result.get("items"))) {
                if (found.size() >= MAX_RESULTS) break;
                if (!(raw instanceof Map<?, ?> car)) continue;
                Long listingId = listingId(car);
                if (listingId == null || availableUnits(car, "available_vehicles") == 0) continue;
                BigDecimal price;
                try {
                    price = bookings.quotePartnerListing(
                            listingId, "car", at(pickup, 10), at(dropoff, 10));
                } catch (ResponseStatusException exception) {
                    continue;
                }
                String name = firstText(car.get("title"), car.get("name"),
                        str(car.get("brand")) + " " + str(car.get("model")));
                Map<String, Object> details = new LinkedHashMap<>();
                details.put("listing_id", listingId);
                details.put("name", name.trim());
                details.put("city", firstText(car.get("pickup_location"), car.get("city")));
                details.put("pickup_date", pickup.toString());
                details.put("dropoff_date", dropoff.toString());
                details.put("days", ChronoUnit.DAYS.between(pickup, dropoff));
                details.put("image_url", car.get("image_url"));
                String summary = details.get("name") + " · " + details.get("city") + " · "
                        + pickup + " → " + dropoff;
                found.add(modelView(remember("car", summary, price, details)));
            }
            return searchResult(found, "cars");
        }

        private Map<String, Object> proposePackage(JsonNode args) {
            JsonNode items = args.path("items");
            if (!items.isArray() || items.isEmpty() || items.size() > 5) {
                return Map.of("error", "items must list 1 to 5 options");
            }
            List<Map<String, Object>> packageItems = new ArrayList<>();
            Map<String, Integer> counts = new LinkedHashMap<>();
            BigDecimal total = BigDecimal.ZERO;
            for (JsonNode item : items) {
                String type = item.path("type").asText("").trim().toLowerCase(Locale.ROOT);
                String ref = item.path("ref").asText("").trim();
                Map<String, Object> entry = new LinkedHashMap<>();
                if ("visa".equals(type) || "VISA".equalsIgnoreCase(ref)) {
                    entry.put("type", "visa");
                    entry.put("summary", arabic
                            ? "طلب مساعدة في تأشيرة دخول ليبيا"
                            : "Libyan visa assistance request");
                    entry.put("price", visaFee);
                    entry.put("details", Map.of("country", LibyaScope.COUNTRY_CODE,
                            "status", "requested"));
                    if (visaFee != null) total = total.add(visaFee);
                } else {
                    Offer offer = offers.get(ref);
                    if (offer == null) {
                        return Map.of("error", "Unknown ref '" + ref + "'. Use only refs that "
                                + "search_flights, search_hotels or search_cars returned in this reply.");
                    }
                    entry.put("type", offer.type());
                    entry.put("ref", offer.ref());
                    entry.put("summary", offer.summary());
                    entry.put("price", offer.price());
                    entry.put("details", offer.details());
                    total = total.add(offer.price());
                }
                String itemType = entry.get("type").toString();
                int count = counts.merge(itemType, 1, Integer::sum);
                if (count > ("flight".equals(itemType) ? 2 : 1)) {
                    return Map.of("error", "A package holds at most two flights "
                            + "(outbound and return) and one hotel, car and visa request.");
                }
                packageItems.add(entry);
            }
            int travelers = Math.max(1, Math.min(9, args.path("travelers").asInt(1)));
            for (Map<String, Object> entry : packageItems) {
                if ("flight".equals(entry.get("type"))) {
                    travelers = (Integer) ((Map<?, ?>) entry.get("details")).get("passengers");
                }
            }
            proposed = packagePayload(packageItems, total, travelers);
            return Map.of(
                    "package_id", proposed.get("package_id"),
                    "total", proposed.get("total"),
                    "currency", CURRENCY,
                    "items", packageItems.stream().map(item -> Map.of(
                            "type", item.get("type"),
                            "summary", item.get("summary"),
                            "price", item.get("price") == null ? "set by the partner" : item.get("price")))
                            .toList(),
                    "note", "The app now shows this package as a card with Confirm and Change. "
                            + "Explain it briefly and ask the user to confirm.");
        }

        private Offer remember(
                String type, String summary, BigDecimal price, Map<String, Object> details) {
            String prefix = switch (type) {
                case "flight" -> "F";
                case "hotel" -> "H";
                default -> "C";
            };
            String ref = prefix + (offers.size() + 1);
            Offer offer = new Offer(ref, type, summary, price,
                    java.util.Collections.unmodifiableMap(new LinkedHashMap<>(details)));
            offers.put(ref, offer);
            return offer;
        }

        private <T> T asUser(Supplier<T> work) {
            if (transaction == null) return work.get();
            return transaction.execute(status -> {
                jdbc.execute("SET LOCAL ROLE zentrip_api_runtime");
                jdbc.queryForObject("SELECT set_config(?, ?, true)", String.class,
                        "app.auth_role", "customer");
                jdbc.queryForObject("SELECT set_config(?, ?, true)", String.class,
                        "app.user_id", Long.toString(userId));
                jdbc.queryForObject("SELECT set_config(?, ?, true)", String.class,
                        "app.partner_id", "");
                return work.get();
            });
        }
    }

    static Map<String, Object> packagePayload(
            List<Map<String, Object>> items, BigDecimal total, int travelers) {
        Map<String, Object> payload = new LinkedHashMap<>();
        payload.put("package_id", UUID.randomUUID().toString());
        payload.put("currency", CURRENCY);
        payload.put("items", items);
        payload.put("total", total.setScale(2, RoundingMode.HALF_UP));
        payload.put("travelers", travelers);
        payload.put("expires_at", Instant.now().plus(PACKAGE_TTL_MINUTES, ChronoUnit.MINUTES)
                .truncatedTo(ChronoUnit.SECONDS).toString());
        return payload;
    }

    private static Map<String, Object> modelView(Offer offer) {
        Map<String, Object> view = new LinkedHashMap<>();
        view.put("ref", offer.ref());
        view.put("summary", offer.summary());
        view.put("total_price", offer.price());
        view.put("currency", CURRENCY);
        offer.details().forEach((key, value) -> {
            if (!"listing_id".equals(key) && !"image_url".equals(key)) view.put(key, value);
        });
        return view;
    }

    private static Map<String, Object> searchResult(List<Map<String, Object>> found, String key) {
        return Map.of(
                key, found,
                "count", found.size(),
                "note", found.isEmpty()
                        ? "Nothing available for these criteria."
                        : "Prices are totals in USD including taxes and fees, from live inventory.");
    }

    static OffsetDateTime at(LocalDate date, int hour) {
        return date.atTime(hour, 0).atOffset(ZoneOffset.UTC);
    }

    private static int availableUnits(Map<?, ?> item, String key) {
        Object value = item.get(key);
        if (value == null) return -1; // unknown: let the booking decide
        try {
            return Integer.parseInt(value.toString().trim());
        } catch (NumberFormatException exception) {
            return -1;
        }
    }

    private static Long listingId(Map<?, ?> item) {
        Object raw = item.get("partner_listing_id");
        if (raw instanceof Number number) return number.longValue();
        try {
            return raw == null ? null : Long.parseLong(raw.toString());
        } catch (NumberFormatException exception) {
            return null;
        }
    }

    /** Money amounts: a number next to a currency word or sign, either side. */
    private static final java.util.regex.Pattern MONEY = java.util.regex.Pattern.compile(
            "(?:\\$|USD|LYD|دولار|دينار|د\\.ل)\\s*([0-9][0-9,٬]*(?:[.٫][0-9]{1,2})?)"
            + "|([0-9][0-9,٬]*(?:[.٫][0-9]{1,2})?)\\s*(?:\\$|USD|LYD|دولار|دينار|د\\.ل)",
            java.util.regex.Pattern.CASE_INSENSITIVE);

    /**
     * Amounts written in a reply that match no price the tools returned in
     * that reply. Only checked once a tool has returned prices; before that,
     * any amount is a general estimate the instructions already label.
     */
    static List<BigDecimal> unverifiedAmounts(String text, java.util.Set<BigDecimal> known) {
        return unverifiedAmounts(text, known, false);
    }

    private static List<BigDecimal> unverifiedAmounts(
            String text, java.util.Set<BigDecimal> known, boolean always) {
        if (text == null || text.isBlank() || known.isEmpty() && !always) return List.of();
        String western = toWesternDigits(text);
        List<BigDecimal> unverified = new ArrayList<>();
        java.util.regex.Matcher matcher = MONEY.matcher(western);
        while (matcher.find()) {
            String raw = matcher.group(1) != null ? matcher.group(1) : matcher.group(2);
            try {
                BigDecimal amount = normalize(new BigDecimal(
                        raw.replace(",", "").replace("٬", "").replace("٫", ".")));
                if (!known.contains(amount)) unverified.add(amount);
            } catch (NumberFormatException ignored) {
                // Not a number after all.
            }
        }
        return unverified;
    }

    private static String toWesternDigits(String text) {
        StringBuilder out = new StringBuilder(text.length());
        for (char c : text.toCharArray()) {
            if (c >= '٠' && c <= '٩') out.append((char) ('0' + (c - '٠')));
            else if (c >= '۰' && c <= '۹') out.append((char) ('0' + (c - '۰')));
            else out.append(c);
        }
        return out.toString();
    }

    private static BigDecimal normalize(BigDecimal amount) {
        return amount.setScale(2, RoundingMode.HALF_UP);
    }

    private static String likeEscape(String value) {
        return value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_");
    }

    private static String clip(String value, int max) {
        return value.length() <= max ? value : value.substring(0, max) + "…";
    }

    private static Object blankToUnknown(Object value) {
        return value == null || String.valueOf(value).isBlank() ? "unknown" : value;
    }

    private static List<?> list(Object value) {
        return value instanceof List<?> list ? list : List.of();
    }

    private static String str(Object value) {
        return value == null ? "" : value.toString();
    }

    private static String firstText(Object... values) {
        for (Object value : values) {
            if (value != null && !value.toString().isBlank()) return value.toString();
        }
        return "";
    }

    private static String text(JsonNode args, String field) {
        JsonNode value = args.path(field);
        return value.isMissingNode() || value.isNull() ? "" : value.asText("").trim();
    }

    private static String required(JsonNode args, String field) {
        String value = text(args, field);
        if (value.isEmpty()) throw invalid(field + " is required");
        if (value.length() > 120) throw invalid(field + " is too long");
        return value;
    }

    private static String upper(JsonNode args, String field) {
        return required(args, field).toUpperCase(Locale.ROOT);
    }

    private static LocalDate date(JsonNode args, String field) {
        try {
            return LocalDate.parse(required(args, field));
        } catch (DateTimeParseException exception) {
            throw invalid(field + " must use YYYY-MM-DD");
        }
    }

    private static LocalDate futureDate(JsonNode args, String field) {
        LocalDate date = date(args, field);
        if (date.isBefore(LocalDate.now())) throw invalid(field + " is in the past");
        return date;
    }

    private static int integer(JsonNode args, String field, int fallback) {
        JsonNode value = args.path(field);
        int result = value.isNumber() ? value.asInt()
                : value.isTextual() ? parseInt(value.asText(), fallback) : fallback;
        if (result < 1 || result > 9) throw invalid(field + " must be between 1 and 9");
        return result;
    }

    private static int parseInt(String value, int fallback) {
        try {
            return Integer.parseInt(value.trim());
        } catch (NumberFormatException exception) {
            return fallback;
        }
    }

    private static BigDecimal decimalOrNull(JsonNode args, String field) {
        JsonNode value = args.path(field);
        if (value.isNumber()) return value.decimalValue();
        if (value.isTextual() && !value.asText().isBlank()) {
            try {
                return new BigDecimal(value.asText().trim());
            } catch (NumberFormatException exception) {
                return null;
            }
        }
        return null;
    }

    private static String cabin(String raw) {
        String cabin = raw == null || raw.isBlank() ? "economy" : raw.trim().toLowerCase(Locale.ROOT);
        if (!List.of("economy", "business", "first").contains(cabin)) {
            throw invalid("cabin must be economy, business or first");
        }
        return cabin;
    }

    private static ResponseStatusException invalid(String message) {
        return new ResponseStatusException(HttpStatus.UNPROCESSABLE_ENTITY, message);
    }

    private static Map<String, Object> property(String type, String description) {
        return Map.of("type", type, "description", description);
    }

    private static Map<String, Object> listOf(String description) {
        return Map.of("type", "array", "description", description,
                "items", Map.of("type", "string"));
    }

    static final List<Map<String, Object>> DECLARATIONS = List.of(
            Map.of(
                    "name", "plan_itinerary",
                    "description", "Plan the sightseeing days of a trip in one Libyan city: the "
                            + "server chooses real landmarks, orders them, and calculates travel "
                            + "and visit times. Saved travel preferences fill every field you "
                            + "leave out, so send only what the user said in this conversation. "
                            + "The app shows the last plan of a reply.",
                    "parameters", Map.of(
                            "type", "object",
                            "properties", Map.ofEntries(
                                    Map.entry("city", property("string", "Libyan city, e.g. Misrata")),
                                    Map.entry("days", property("integer", "Number of days, 1 to 7, only if the user stated it")),
                                    Map.entry("start_date", property("string", "First day, YYYY-MM-DD, only if the user gave a date")),
                                    Map.entry("day_start", property("string", "Daily start time HH:MM, 24-hour")),
                                    Map.entry("day_end", property("string", "Daily end time HH:MM, 24-hour")),
                                    Map.entry("interests", listOf("Any of culture, food, nature, beaches, history, shopping, adventure")),
                                    Map.entry("budget", property("string", "budget, balanced or luxury")),
                                    Map.entry("pace", property("string", "relaxed, balanced or packed")),
                                    Map.entry("include", listOf("Places the user insists on")),
                                    Map.entry("exclude", listOf("Places the user does not want")),
                                    Map.entry("radius_km", property("integer", "How far from the city to go, 1 to 45; default 25"))),
                            "required", List.of("city"))),
            Map.of(
                    "name", "search_flights",
                    "description", "Search bookable Scoutly partner flights (domestic Libyan routes). "
                            + "Returns up to 5 offers with a ref and the total price for all travelers.",
                    "parameters", Map.of(
                            "type", "object",
                            "properties", Map.of(
                                    "origin", property("string", "Origin airport IATA code, e.g. MJI"),
                                    "destination", property("string", "Destination airport IATA code, e.g. BEN"),
                                    "depart_date", property("string", "Departure date YYYY-MM-DD"),
                                    "return_date", property("string", "Optional return date YYYY-MM-DD"),
                                    "passengers", property("integer", "Number of travelers, 1 to 9"),
                                    "cabin", property("string", "economy, business or first")),
                            "required", List.of("origin", "destination", "depart_date", "passengers"))),
            Map.of(
                    "name", "search_hotels",
                    "description", "Search bookable Scoutly partner hotels in a Libyan city. "
                            + "Returns up to 5 offers with a ref and the total stay price.",
                    "parameters", Map.of(
                            "type", "object",
                            "properties", Map.of(
                                    "destination", property("string", "City, e.g. Benghazi"),
                                    "check_in", property("string", "Check-in date YYYY-MM-DD"),
                                    "check_out", property("string", "Check-out date YYYY-MM-DD"),
                                    "guests", property("integer", "Number of guests, 1 to 9"),
                                    "budget", property("number", "Optional maximum stay total in USD")),
                            "required", List.of("destination", "check_in", "check_out", "guests"))),
            Map.of(
                    "name", "search_cars",
                    "description", "Search bookable Scoutly partner rental cars in a Libyan city. "
                            + "Returns up to 5 offers with a ref and the total rental price.",
                    "parameters", Map.of(
                            "type", "object",
                            "properties", Map.of(
                                    "pickup_location", property("string", "City or area, e.g. Tripoli"),
                                    "pickup_date", property("string", "Pick-up date YYYY-MM-DD"),
                                    "dropoff_date", property("string", "Drop-off date YYYY-MM-DD")),
                            "required", List.of("pickup_location", "pickup_date", "dropoff_date"))),
            Map.of(
                    "name", "lookup_attractions",
                    "description", "Look up Libyan attractions in Scoutly's catalog: "
                            + "description, opening hours, best time to visit and entry fee. "
                            + "Use it before stating any of these facts.",
                    "parameters", Map.of(
                            "type", "object",
                            "properties", Map.of(
                                    "query", property("string", "Attraction name in English or Arabic, e.g. Leptis Magna"),
                                    "city", property("string", "Optional city, e.g. Khoms")))),
            Map.of(
                    "name", "propose_package",
                    "description", "Show the user a travel package built from options the searches "
                            + "in this reply returned. Include only services the user asked for. "
                            + "The server calculates every price and the total.",
                    "parameters", Map.of(
                            "type", "object",
                            "properties", Map.of(
                                    "items", Map.of(
                                            "type", "array",
                                            "description", "Chosen options: {ref} from a search, or {type: \"visa\"} "
                                                    + "for a Libyan visa assistance request",
                                            "items", Map.of(
                                                    "type", "object",
                                                    "properties", Map.of(
                                                            "ref", property("string", "Ref returned by a search"),
                                                            "type", property("string", "Only \"visa\" for a visa request")))),
                                    "travelers", property("integer", "Number of travelers")),
                            "required", List.of("items"))));
}

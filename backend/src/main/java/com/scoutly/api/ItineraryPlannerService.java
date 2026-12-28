package com.scoutly.api;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.springframework.stereotype.Service;

/**
 * Chooses, orders and times the landmarks of a trip. Plain, deterministic
 * logic without any AI call: the same input always gives the same plan.
 * {@code docs/itinerary-planner.md} explains the method.
 */
@Service
public class ItineraryPlannerService {

    // Score weights -----------------------------------------------------------
    // Every part is between 0 and 1 and the weights add up to 1.

    /** What the traveler likes matters most. */
    static final double WEIGHT_INTEREST = 0.45;
    /** Near places leave more of the day for visits. */
    static final double WEIGHT_PROXIMITY = 0.20;
    /** Two sources and known hours make a stop less likely to disappoint. */
    static final double WEIGHT_QUALITY = 0.15;
    /** Only counts where an entry fee is known, which is still rare. */
    static final double WEIGHT_BUDGET = 0.10;
    /** Falls with every place of the same category already chosen. */
    static final double WEIGHT_VARIETY = 0.10;

    /** How well each category answers an interest. No row: no data for it. */
    static final Map<String, Map<String, Double>> INTEREST_CATEGORIES = Map.of(
            "history", Map.of("historical", 1.0, "museum", 0.9, "architecture", 0.6,
                    "landmark", 0.3),
            "culture", Map.of("architecture", 1.0, "museum", 1.0, "historical", 0.8,
                    "landmark", 0.5, "market", 0.5),
            "nature", Map.of("natural", 1.0, "beach", 0.6, "park", 0.5),
            "beaches", Map.of("beach", 1.0, "natural", 0.3),
            "adventure", Map.of("natural", 0.8, "beach", 0.4),
            "shopping", Map.of("market", 1.0));

    static final Map<String, Integer> STOPS_PER_DAY =
            Map.of("relaxed", 3, "balanced", 4, "packed", 6);
    /** The entry fee at which the budget part of the score reaches 0. */
    static final Map<String, Integer> HIGHEST_FEE =
            Map.of("budget", 10, "balanced", 30, "luxury", 100);

    /** Up to this many stops every order is tried. */
    static final int EXHAUSTIVE_STOPS = 7;
    /** The longest wait for a place to open. */
    private static final int LONGEST_WAIT_MINUTES = 60;
    private static final int LISTED_CANDIDATES = 20;

    /** A landmark whose exact position is known. */
    record Place(
            String id, String name, String nameAr, double latitude, double longitude,
            String category, String imageUrl, List<String> sources,
            LandmarkDataset.OpeningHours hours, String hoursText,
            Integer visitMinutes, BigDecimal entryFee, Set<String> keys) {}

    /** A landmark that cannot be scheduled because its position is not exact. */
    record Unlocated(String id, String name, String nameAr) {}

    record Request(
            String city, String cityAr, int days, LocalDate startDate,
            LocalTime firstDayStart, LocalTime dayStart, LocalTime dayEnd,
            double startLatitude, double startLongitude, boolean userLocation,
            List<String> interests, String budget, String pace,
            List<String> include, List<String> exclude, int radiusMeters) {}

    interface TravelTimes {
        RoadRouteService.TravelTable between(List<double[]> points);
    }

    private record Scored(
            Place place, double interest, String matchedInterest, double proximity,
            double kilometers, Double budget, double quality, double variety,
            boolean requested) {
        double total() {
            return WEIGHT_INTEREST * interest + WEIGHT_PROXIMITY * proximity
                    + WEIGHT_QUALITY * quality
                    + (budget == null ? 0 : WEIGHT_BUDGET * budget)
                    + WEIGHT_VARIETY * variety;
        }

        Scored withVariety(double value) {
            return new Scored(place, interest, matchedInterest, proximity, kilometers,
                    budget, quality, value, requested);
        }
    }

    private record Timed(Scored stop, int index, int arrival, int visitStart, int departure,
                         int travelMinutes, double travelMeters, String hoursStatus) {}

    private record Schedule(List<Timed> stops, double travelSeconds) {}

    private record Dropped(Place place, String code) {}

    private record PlannedDay(int day, Schedule schedule, boolean reordered) {}

    private record Trip(List<PlannedDay> days, List<Dropped> dropped) {
        int stops() {
            return days.stream().mapToInt(day -> day.schedule().stops().size()).sum();
        }
    }

    // Planning ----------------------------------------------------------------

    public Map<String, Object> plan(
            Request request, List<Place> places, List<Unlocated> unlocated,
            TravelTimes travelTimes) {
        List<Map<String, Object>> warnings = new ArrayList<>();
        List<Dropped> dropped = new ArrayList<>();

        List<Place> open = new ArrayList<>();
        Set<String> requested = requestedIds(request, places, unlocated, warnings);
        for (Place place : places.stream().sorted(Comparator.comparing(Place::id)).toList()) {
            if (matches(place, request.exclude())) continue;
            if (openOnSomeDay(place, request)) open.add(place);
            else dropped.add(new Dropped(place, "CLOSED_ON_TRIP_DAYS"));
        }

        int perDay = STOPS_PER_DAY.get(request.pace());
        List<Scored> rated = open.stream()
                .map(place -> rate(place, request, requested.contains(place.id()))).toList();
        // A place that matches none of the given interests never fills a day.
        List<Scored> suitable = rated.stream().filter(stop -> request.interests().isEmpty()
                || stop.interest() > 0 || stop.requested()).toList();
        List<Scored> selected = select(suitable, perDay * request.days());

        List<double[]> points = new ArrayList<>();
        points.add(new double[] {request.startLatitude(), request.startLongitude()});
        selected.forEach(stop -> points.add(
                new double[] {stop.place().latitude(), stop.place().longitude()}));
        RoadRouteService.TravelTable travel = selected.isEmpty() ? null
                : travelTimes.between(points);

        Trip trip = travel == null ? new Trip(List.of(), List.of())
                : shortestTrip(selected, travel, request, perDay);
        dropped.addAll(trip.dropped());
        List<Map<String, Object>> days = new ArrayList<>();
        List<Scored> scheduled = new ArrayList<>();
        Set<String> unknownHours = new LinkedHashSet<>();
        Set<String> unknownOpening = new LinkedHashSet<>();
        Set<String> dayDependent = new LinkedHashSet<>();
        for (PlannedDay day : trip.days()) {
            days.add(dayView(day.day(), date(request, day.day()), day.schedule(), travel,
                    request, day.reordered()));
            for (Timed stop : day.schedule().stops()) {
                scheduled.add(stop.stop());
                switch (stop.hoursStatus()) {
                    case "unknown" -> unknownHours.add(stop.stop().place().id());
                    case "opening_unknown" -> unknownOpening.add(stop.stop().place().id());
                    case "depends_on_day" -> dayDependent.add(stop.stop().place().id());
                    default -> { }
                }
            }
        }
        long matching = request.interests().isEmpty() ? rated.size()
                : rated.stream().filter(stop -> stop.interest() > 0).count();
        List<String> noData = interestsWithoutData(request, places);

        addWarnings(warnings, request, open, selected, scheduled, travel, perDay,
                unknownHours, unknownOpening, dayDependent, unlocated, dropped,
                matching, days.size(), noData);

        Map<String, Object> plan = new LinkedHashMap<>();
        plan.put("type", "itinerary");
        plan.put("status", scheduled.isEmpty() ? "empty"
                : scheduled.size() < perDay * request.days() ? "partial" : "ok");
        plan.put("city", request.city());
        plan.put("city_ar", request.cityAr());
        plan.put("start", start(request));
        plan.put("preferences", preferences(request, noData));
        plan.put("travel_source", travel == null ? null : travel.source());
        plan.put("days", days);
        plan.put("totals", tripTotals(days, scheduled));
        plan.put("candidates", candidates(rated, selected, scheduled));
        plan.put("dropped", dropped.stream().map(ItineraryPlannerService::droppedView).toList());
        plan.put("not_scheduled", unlocated.stream()
                .filter(place -> !matchesName(Set.of(LibyanPlaces.key(place.name()),
                        LibyanPlaces.key(place.nameAr())), place.id(), request.exclude()))
                .map(place -> {
                    Map<String, Object> view = names(place.id(), place.name(), place.nameAr());
                    view.put("reason", text("Not scheduled: exact location unknown.",
                            "لم يُجدول: موقعه الدقيق غير معروف."));
                    return view;
                }).toList());
        plan.put("warnings", warnings);
        if (travel != null) plan.put("travel_attribution", travel.attribution());
        return plan;
    }

    private static LocalDate date(Request request, int day) {
        return request.startDate() == null ? null : request.startDate().plusDays(day);
    }

    /** A trip that starts today begins later than the usual start of the day. */
    private static LocalTime startOf(Request request, LocalDate date) {
        return date != null && date.equals(request.startDate())
                ? request.firstDayStart() : request.dayStart();
    }

    // Score -------------------------------------------------------------------

    /** The interests that no located place here answers at all. */
    private static List<String> interestsWithoutData(Request request, List<Place> places) {
        return request.interests().stream().filter(interest -> {
            Map<String, Double> categories = INTEREST_CATEGORIES.getOrDefault(interest, Map.of());
            return places.stream().noneMatch(place -> categories.containsKey(place.category()));
        }).toList();
    }

    private static Scored rate(Place place, Request request, boolean requested) {
        double interest = 0;
        String matched = null;
        for (String wanted : request.interests()) {
            double value = INTEREST_CATEGORIES.getOrDefault(wanted, Map.of())
                    .getOrDefault(place.category(), 0.0);
            if (value > interest) {
                interest = value;
                matched = wanted;
            }
        }
        double meters = LibyanPlaces.meters(request.startLatitude(), request.startLongitude(),
                place.latitude(), place.longitude());
        double proximity = Math.max(0, 1 - meters / request.radiusMeters());
        Double budget = place.entryFee() == null ? null : Math.max(0, 1
                - place.entryFee().doubleValue() / HIGHEST_FEE.get(request.budget()));
        double quality = (place.sources().isEmpty() ? 0 : 0.4)
                + (place.sources().size() < 2 ? 0 : 0.2)
                + (place.hours() == null ? 0 : 0.4);
        return new Scored(place, interest, matched, proximity, meters / 1000, budget,
                quality, 1, requested);
    }

    /** Takes the best place again and again, as variety changes with each choice. */
    private static List<Scored> select(List<Scored> rated, int limit) {
        List<Scored> left = new ArrayList<>(rated);
        List<Scored> chosen = new ArrayList<>();
        Map<String, Integer> categories = new HashMap<>();
        while (chosen.size() < limit && !left.isEmpty()) {
            Scored best = null;
            Scored original = null;
            for (Scored candidate : left) {
                Scored current = candidate.withVariety(variety(categories, candidate));
                if (best == null || current.requested() && !best.requested()
                        || current.requested() == best.requested()
                                && current.total() > best.total() + 1e-9) {
                    best = current;
                    original = candidate;
                }
            }
            left.remove(original);
            chosen.add(best);
            categories.merge(best.place().category(), 1, Integer::sum);
        }
        return chosen;
    }

    private static double variety(Map<String, Integer> categories, Scored candidate) {
        return 1.0 / (1 + categories.getOrDefault(candidate.place().category(), 0));
    }

    // Days --------------------------------------------------------------------

    /** The fewest days that fit as many of the stops as the whole trip would. */
    private static Trip shortestTrip(
            List<Scored> stops, RoadRouteService.TravelTable travel, Request request,
            int perDay) {
        Trip best = null;
        for (int count = (stops.size() + perDay - 1) / perDay; count <= request.days(); count++) {
            Trip trip = trip(stops, travel, request, perDay, count);
            if (best == null || trip.stops() > best.stops()) best = trip;
            if (best.stops() == stops.size()) break;
        }
        return best;
    }

    private static Trip trip(
            List<Scored> stops, RoadRouteService.TravelTable travel, Request request,
            int perDay, int count) {
        List<Dropped> dropped = new ArrayList<>();
        List<PlannedDay> days = new ArrayList<>();
        List<List<Integer>> groups = group(stops, travel, request, perDay, count, dropped);
        for (int day = 0; day < groups.size(); day++) {
            List<Integer> group = new ArrayList<>(groups.get(day));
            Schedule schedule = fit(
                    group, stops, travel, request, date(request, day), dropped);
            if (schedule.stops().isEmpty()) continue;
            days.add(new PlannedDay(day, schedule,
                    !indexes(schedule).equals(shortestOrder(group, travel.seconds()))));
        }
        return new Trip(days, dropped);
    }

    /**
     * Splits the stops (numbered from 1, 0 is the start point) into days of
     * places that are near each other, on a day when they are open.
     */
    private static List<List<Integer>> group(
            List<Scored> stops, RoadRouteService.TravelTable travel, Request request,
            int perDay, int tripDays, List<Dropped> dropped) {
        int count = Math.min(tripDays, stops.size());
        List<List<Integer>> days = new ArrayList<>();
        for (int day = 0; day < tripDays; day++) days.add(new ArrayList<>());
        Set<Integer> left = new LinkedHashSet<>();
        for (int stop = 1; stop <= stops.size(); stop++) left.add(stop);
        double[][] seconds = travel.seconds();

        // Each day starts from the place farthest from the other days' places.
        for (int day = 0; day < count; day++) {
            int seed = -1;
            double farthest = -1;
            for (int stop : left) {
                if (!openOn(stops.get(stop - 1).place(), date(request, day))) continue;
                double nearest = count == 1 ? 0 : day == 0 ? seconds[0][stop]
                        : Double.MAX_VALUE;
                for (int other = 0; other < day; other++) {
                    for (int member : days.get(other)) {
                        nearest = Math.min(nearest, between(seconds, stop, member));
                    }
                }
                if (nearest > farthest) {
                    farthest = nearest;
                    seed = stop;
                }
            }
            if (seed < 0) continue;
            days.get(day).add(seed);
            left.remove(seed);
        }
        while (!left.isEmpty()) {
            int bestStop = -1;
            int bestDay = -1;
            double nearest = Double.MAX_VALUE;
            for (int stop : left) {
                for (int day = 0; day < days.size(); day++) {
                    List<Integer> members = days.get(day);
                    if (members.size() >= perDay
                            || !openOn(stops.get(stop - 1).place(), date(request, day))) {
                        continue;
                    }
                    double distance = members.stream()
                            .mapToDouble(member -> between(seconds, stop, member))
                            .min().orElse(seconds[0][stop]);
                    if (distance < nearest) {
                        nearest = distance;
                        bestStop = stop;
                        bestDay = day;
                    }
                }
            }
            if (bestStop < 0) { // the days on which these are open are full
                left.forEach(stop -> dropped.add(
                        new Dropped(stops.get(stop - 1).place(), "OPEN_DAYS_FULL")));
                break;
            }
            days.get(bestDay).add(bestStop);
            left.remove(bestStop);
        }
        exchange(days, stops, seconds, request);
        return days;
    }

    /** Swaps places between days while that brings each day's places closer. */
    private static void exchange(
            List<List<Integer>> days, List<Scored> stops, double[][] seconds,
            Request request) {
        for (int pass = 0; pass < 20; pass++) {
            boolean improved = false;
            for (int a = 0; a < days.size(); a++) {
                for (int b = a + 1; b < days.size(); b++) {
                    for (int i = 0; i < days.get(a).size(); i++) {
                        for (int j = 0; j < days.get(b).size(); j++) {
                            int first = days.get(a).get(i);
                            int second = days.get(b).get(j);
                            if (!openOn(stops.get(first - 1).place(), date(request, b))
                                    || !openOn(stops.get(second - 1).place(),
                                            date(request, a))) {
                                continue;
                            }
                            double before = spread(days.get(a), seconds)
                                    + spread(days.get(b), seconds);
                            days.get(a).set(i, second);
                            days.get(b).set(j, first);
                            if (spread(days.get(a), seconds) + spread(days.get(b), seconds)
                                    < before - 1) {
                                improved = true;
                            } else {
                                days.get(a).set(i, first);
                                days.get(b).set(j, second);
                            }
                        }
                    }
                }
            }
            if (!improved) return;
        }
    }

    private static double spread(List<Integer> day, double[][] seconds) {
        double total = 0;
        for (int i = 0; i < day.size(); i++) {
            for (int j = i + 1; j < day.size(); j++) {
                total += between(seconds, day.get(i), day.get(j));
            }
        }
        return total;
    }

    private static double between(double[][] seconds, int first, int second) {
        return (seconds[first][second] + seconds[second][first]) / 2;
    }

    // Order -------------------------------------------------------------------

    /**
     * The stops in the order with the least travel from the start point (row 0
     * of {@code seconds}): every order for small days, otherwise the nearest
     * place each time, improved by 2-opt.
     */
    static List<Integer> shortestOrder(List<Integer> stops, double[][] seconds) {
        List<Integer> sorted = stops.stream().sorted().toList();
        if (sorted.size() <= EXHAUSTIVE_STOPS) {
            Best best = new Best();
            everyOrder(sorted, new ArrayList<>(), 0, 0, seconds, best);
            return best.order;
        }
        List<Integer> order = nearestNeighbour(sorted, seconds);
        List<Integer> given = new ArrayList<>(stops);
        // Never worse than the order it was given.
        return twoOpt(travel(given, seconds) < travel(order, seconds) ? given : order, seconds);
    }

    private static final class Best {
        private List<Integer> order = List.of();
        private double travel = Double.MAX_VALUE;
    }

    private static void everyOrder(
            List<Integer> stops, List<Integer> path, int at, double travelled,
            double[][] seconds, Best best) {
        if (travelled >= best.travel) return;
        if (path.size() == stops.size()) {
            best.order = List.copyOf(path);
            best.travel = travelled;
            return;
        }
        for (int stop : stops) {
            if (path.contains(stop)) continue;
            path.add(stop);
            everyOrder(stops, path, stop, travelled + seconds[at][stop], seconds, best);
            path.removeLast();
        }
    }

    private static List<Integer> nearestNeighbour(List<Integer> stops, double[][] seconds) {
        List<Integer> left = new ArrayList<>(stops);
        List<Integer> order = new ArrayList<>();
        int at = 0;
        while (!left.isEmpty()) {
            Integer next = left.getFirst();
            for (Integer stop : left) if (seconds[at][stop] < seconds[at][next]) next = stop;
            left.remove(next);
            order.add(next);
            at = next;
        }
        return order;
    }

    private static List<Integer> twoOpt(List<Integer> start, double[][] seconds) {
        List<Integer> order = new ArrayList<>(start);
        double current = travel(order, seconds);
        for (boolean improved = true; improved; ) {
            improved = false;
            for (int from = 0; from < order.size() - 1; from++) {
                for (int to = from + 1; to < order.size(); to++) {
                    List<Integer> changed = new ArrayList<>(order);
                    java.util.Collections.reverse(changed.subList(from, to + 1));
                    double travel = travel(changed, seconds);
                    if (travel < current - 1e-6) {
                        order = changed;
                        current = travel;
                        improved = true;
                    }
                }
            }
        }
        return order;
    }

    static double travel(List<Integer> order, double[][] seconds) {
        double total = 0;
        int at = 0;
        for (int stop : order) {
            total += seconds[at][stop];
            at = stop;
        }
        return total;
    }

    // Timetable ---------------------------------------------------------------

    /**
     * The shortest timetable that respects the day and the opening hours.
     * Drops stops from {@code group} until there is one.
     */
    private static Schedule fit(
            List<Integer> group, List<Scored> stops, RoadRouteService.TravelTable travel,
            Request request, LocalDate date, List<Dropped> dropped) {
        while (!group.isEmpty()) {
            Schedule schedule = schedule(group, stops, travel, request, date, true);
            if (schedule != null) return schedule;
            Integer victim = victim(group, stops, travel, request, date);
            boolean hoursOnly = schedule(group, stops, travel, request, date, false) != null;
            group.remove(victim);
            dropped.add(new Dropped(stops.get(victim - 1).place(),
                    hoursOnly ? "CLOSED_AT_ARRIVAL" : "DAY_TOO_SHORT"));
        }
        return new Schedule(List.of(), 0);
    }

    /**
     * A stop that cannot be visited even on its own goes first, then the
     * lowest-scoring stop whose removal solves the conflict, then the
     * lowest-scoring one. Places the traveler asked for go last.
     */
    private static Integer victim(
            List<Integer> group, List<Scored> stops, RoadRouteService.TravelTable travel,
            Request request, LocalDate date) {
        List<Integer> weakestFirst = group.stream()
                .sorted(Comparator.comparing((Integer stop) -> stops.get(stop - 1).requested())
                        .thenComparing(stop -> stops.get(stop - 1).total())
                        .thenComparing(stop -> stop)).toList();
        for (Integer stop : weakestFirst) {
            if (schedule(List.of(stop), stops, travel, request, date, true) == null) return stop;
        }
        for (Integer stop : weakestFirst) {
            List<Integer> rest = new ArrayList<>(group);
            rest.remove(stop);
            if (schedule(rest, stops, travel, request, date, true) != null) return stop;
        }
        return weakestFirst.getFirst();
    }

    /** Null when no order fits. */
    private static Schedule schedule(
            List<Integer> group, List<Scored> stops, RoadRouteService.TravelTable travel,
            Request request, LocalDate date, boolean checkHours) {
        List<Integer> order = shortestOrder(group, travel.seconds());
        List<Timed> timed = new ArrayList<>();
        int at = 0;
        int time = minutes(startOf(request, date));
        for (int stop : order) {
            Timed visit = visit(stops.get(stop - 1), stop, at, time, travel, request, date,
                    checkHours);
            if (visit == null) {
                if (group.size() > EXHAUSTIVE_STOPS) return null;
                Schedule[] best = new Schedule[1];
                everyTimetable(group.stream().sorted().toList(), stops, new ArrayList<>(), 0,
                        travel, request, date, checkHours, best);
                return best[0];
            }
            timed.add(visit);
            time = visit.departure();
            at = stop;
        }
        return new Schedule(timed, travel(order, travel.seconds()));
    }

    private static void everyTimetable(
            List<Integer> group, List<Scored> stops, List<Timed> path, double travelled,
            RoadRouteService.TravelTable travel, Request request, LocalDate date,
            boolean checkHours, Schedule[] best) {
        if (best[0] != null && travelled >= best[0].travelSeconds()) return;
        if (path.size() == group.size()) {
            best[0] = new Schedule(List.copyOf(path), travelled);
            return;
        }
        int at = path.isEmpty() ? 0 : path.getLast().index();
        int time = path.isEmpty() ? minutes(startOf(request, date))
                : path.getLast().departure();
        for (int stop : group) {
            if (path.stream().anyMatch(visited -> visited.index() == stop)) continue;
            Timed visit = visit(stops.get(stop - 1), stop, at, time, travel, request, date,
                    checkHours);
            if (visit == null) continue;
            path.add(visit);
            everyTimetable(group, stops, path, travelled + travel.seconds()[at][stop], travel,
                    request, date, checkHours, best);
            path.removeLast();
        }
    }

    /** One stop's times, or null when the visit does not fit there. */
    private static Timed visit(
            Scored stop, int index, int from, int time, RoadRouteService.TravelTable travel,
            Request request, LocalDate date, boolean checkHours) {
        int travelMinutes = (int) Math.ceil(travel.seconds()[from][index] / 60 - 1e-6);
        int arrival = time + travelMinutes;
        int begin = arrival;
        int visit = duration(stop.place()).minutes();
        String status = "unknown";
        LandmarkDataset.OpeningHours hours = stop.place().hours();
        LandmarkDataset.Hours today = null;
        if (hours != null) {
            today = date != null ? hours.days().get(date.getDayOfWeek()) : everyDay(hours);
            status = today == null ? "depends_on_day"
                    : today.opens() == null || today.closes() == null
                            ? "opening_unknown" : "within_hours";
        }
        if (checkHours && today != null) {
            if (today.opens() != null && begin < minutes(today.opens())) {
                begin = minutes(today.opens());
                if (begin - arrival > LONGEST_WAIT_MINUTES) return null;
            }
            if (today.closes() != null && begin + visit > minutes(today.closes())) return null;
        }
        int departure = begin + visit;
        if (departure > minutes(request.dayEnd())) return null;
        return new Timed(stop, index, arrival, begin, departure, travelMinutes,
                travel.meters()[from][index], status);
    }

    private static LandmarkDataset.VisitDuration duration(Place place) {
        return LandmarkDataset.visitDuration(place.category(), place.visitMinutes());
    }

    /** The hours when they are the same on all seven days, otherwise null. */
    private static LandmarkDataset.Hours everyDay(LandmarkDataset.OpeningHours hours) {
        return hours.days().size() == 7 && new HashSet<>(hours.days().values()).size() == 1
                ? hours.days().values().iterator().next() : null;
    }

    private static boolean openOn(Place place, LocalDate date) {
        return date == null || place.hours() == null
                || place.hours().days().containsKey(date.getDayOfWeek());
    }

    private static boolean openOnSomeDay(Place place, Request request) {
        for (int day = 0; day < request.days(); day++) {
            if (openOn(place, date(request, day))) return true;
        }
        return false;
    }

    private static int minutes(LocalTime time) {
        return LocalTime.MAX.equals(time) ? 24 * 60 : time.getHour() * 60 + time.getMinute();
    }

    private static String clock(int minutes) {
        return "%02d:%02d".formatted(minutes / 60, minutes % 60);
    }

    private static List<Integer> indexes(Schedule schedule) {
        return schedule.stops().stream().map(Timed::index).toList();
    }

    // Requested names ---------------------------------------------------------

    private static Set<String> requestedIds(
            Request request, List<Place> places, List<Unlocated> unlocated,
            List<Map<String, Object>> warnings) {
        Set<String> ids = new LinkedHashSet<>();
        List<String> missing = new ArrayList<>();
        for (String name : request.include()) {
            List<Place> found = places.stream()
                    .filter(place -> matches(place, List.of(name))).toList();
            if (found.isEmpty()) missing.add(name);
            // A short name such as "beach" asks for the first of them only.
            else ids.add(found.getFirst().id());
        }
        if (!missing.isEmpty()) {
            Map<String, Object> warning = warning("INCLUDE_NOT_FOUND",
                    "Not in the plan because no exact location is known here: "
                            + String.join(", ", missing) + ".",
                    "لم يدخل الخطة لعدم وجود موقع دقيق له هنا: " + String.join("، ", missing) + ".");
            warnings.add(warning);
        }
        return ids;
    }

    private static boolean matches(Place place, List<String> names) {
        return matchesName(place.keys(), place.id(), names);
    }

    private static boolean matchesName(Set<String> keys, String id, List<String> names) {
        for (String name : names) {
            if (id.equals(name)) return true;
            String wanted = LibyanPlaces.key(name);
            if (wanted.length() < 3) continue;
            if (keys.stream().anyMatch(key -> (" " + key + " ").contains(" " + wanted + " "))) {
                return true;
            }
        }
        return false;
    }

    // Output ------------------------------------------------------------------

    private static Map<String, Object> dayView(
            int day, LocalDate date, Schedule schedule, RoadRouteService.TravelTable travel,
            Request request, boolean reordered) {
        List<Map<String, Object>> stops = new ArrayList<>();
        int travelMinutes = 0;
        int visitMinutes = 0;
        double meters = 0;
        for (Timed timed : schedule.stops()) {
            Place place = timed.stop().place();
            LandmarkDataset.VisitDuration duration = duration(place);
            Map<String, Object> stop = names(place.id(), place.name(), place.nameAr());
            stop.put("category", place.category());
            stop.put("latitude", place.latitude());
            stop.put("longitude", place.longitude());
            stop.put("image_url", place.imageUrl());
            stop.put("arrival", clock(timed.arrival()));
            stop.put("visit_start", clock(timed.visitStart()));
            stop.put("departure", clock(timed.departure()));
            stop.put("visit_minutes", duration.minutes());
            stop.put("visit_minutes_estimated", duration.estimated());
            stop.put("travel_minutes", timed.travelMinutes());
            stop.put("travel_km", round(timed.travelMeters() / 1000, 1));
            stop.put("hours_status", timed.hoursStatus());
            stop.put("opening_hours_text", place.hoursText());
            stop.put("entry_fee", place.entryFee());
            stop.put("score", round(timed.stop().total(), 3));
            stop.put("score_breakdown", breakdown(timed.stop()));
            stop.put("reason", reason(timed.stop()));
            stops.add(stop);
            travelMinutes += timed.travelMinutes();
            visitMinutes += duration.minutes();
            meters += timed.travelMeters();
        }
        int last = schedule.stops().getLast().index();
        Map<String, Object> view = new LinkedHashMap<>();
        view.put("day", day + 1);
        view.put("date", date == null ? null : date.toString());
        view.put("starts_at", clock(minutes(startOf(request, date))));
        view.put("ends_at", clock(schedule.stops().getLast().departure()));
        view.put("reordered_for_hours", reordered);
        view.put("stops", stops);
        Map<String, Object> totals = new LinkedHashMap<>();
        totals.put("stops", stops.size());
        totals.put("travel_minutes", travelMinutes);
        totals.put("travel_km", round(meters / 1000, 1));
        totals.put("visit_minutes", visitMinutes);
        // Information only: the way back is not part of the day's hours.
        totals.put("return_minutes",
                (int) Math.ceil(travel.seconds()[last][0] / 60 - 1e-6));
        view.put("totals", totals);
        return view;
    }

    private static Map<String, Object> tripTotals(
            List<Map<String, Object>> days, List<Scored> scheduled) {
        BigDecimal fees = scheduled.stream().map(stop -> stop.place().entryFee())
                .filter(java.util.Objects::nonNull).reduce(BigDecimal.ZERO, BigDecimal::add);
        long unknown = scheduled.stream().filter(stop -> stop.place().entryFee() == null).count();
        int travel = 0;
        for (Map<String, Object> day : days) {
            travel += (Integer) ((Map<?, ?>) day.get("totals")).get("travel_minutes");
        }
        Map<String, Object> totals = new LinkedHashMap<>();
        totals.put("days", days.size());
        totals.put("stops", scheduled.size());
        totals.put("travel_minutes", travel);
        totals.put("known_entry_fees", unknown == scheduled.size() ? null : fees);
        totals.put("stops_without_known_fee", unknown);
        return totals;
    }

    private static Map<String, Object> breakdown(Scored stop) {
        Map<String, Object> parts = new LinkedHashMap<>();
        Map<String, Object> interest = part(stop.interest(), WEIGHT_INTEREST);
        interest.put("matched", stop.matchedInterest());
        parts.put("interest", interest);
        Map<String, Object> proximity = part(stop.proximity(), WEIGHT_PROXIMITY);
        proximity.put("km_from_start", round(stop.kilometers(), 1));
        parts.put("proximity", proximity);
        parts.put("quality", part(stop.quality(), WEIGHT_QUALITY));
        parts.put("budget", part(stop.budget(), WEIGHT_BUDGET));
        parts.put("variety", part(stop.variety(), WEIGHT_VARIETY));
        return parts;
    }

    private static Map<String, Object> part(Double value, double weight) {
        Map<String, Object> part = new LinkedHashMap<>();
        part.put("value", value == null ? null : round(value, 3));
        part.put("weight", weight);
        part.put("points", value == null ? 0.0 : round(value * weight, 3));
        if (value == null) part.put("status", "no_data");
        return part;
    }

    private static final Map<String, String[]> INTEREST_NAMES = Map.of(
            "history", new String[] {"history", "التاريخ"},
            "culture", new String[] {"culture", "الثقافة"},
            "nature", new String[] {"nature", "الطبيعة"},
            "beaches", new String[] {"beaches", "الشواطئ"},
            "adventure", new String[] {"adventure", "المغامرة"},
            "food", new String[] {"food", "الطعام"},
            "shopping", new String[] {"shopping", "التسوق"});

    private static Map<String, String> reason(Scored stop) {
        String english;
        String arabic;
        if (stop.requested()) {
            english = "You asked for it";
            arabic = "طلبته أنت";
        } else if (stop.matchedInterest() != null) {
            String[] name = INTEREST_NAMES.get(stop.matchedInterest());
            english = "Matches your interest in " + name[0];
            arabic = "يناسب اهتمامك: " + name[1];
        } else {
            english = "Fills the day near your other stops";
            arabic = "يكمل يومك بجوار بقية المحطات";
        }
        String km = String.valueOf(round(stop.kilometers(), 1));
        return text(english + " · " + km + " km from the start",
                arabic + " · على بعد " + km + " كم من نقطة البداية");
    }

    private static List<Map<String, Object>> candidates(
            List<Scored> rated, List<Scored> selected, List<Scored> scheduled) {
        Map<String, Scored> chosen = new HashMap<>();
        Map<String, Integer> categories = new HashMap<>();
        selected.forEach(stop -> {
            chosen.put(stop.place().id(), stop);
            categories.merge(stop.place().category(), 1, Integer::sum);
        });
        Set<String> used = new HashSet<>();
        scheduled.forEach(stop -> used.add(stop.place().id()));
        return rated.stream()
                .map(stop -> chosen.getOrDefault(stop.place().id(),
                        stop.withVariety(variety(categories, stop))))
                .sorted(Comparator.comparing((Scored stop) -> !used.contains(stop.place().id()))
                        .thenComparing(stop -> -stop.total())
                        .thenComparing(stop -> stop.place().id()))
                .limit(LISTED_CANDIDATES)
                .map(stop -> {
                    Place place = stop.place();
                    Map<String, Object> view = names(place.id(), place.name(), place.nameAr());
                    view.put("category", place.category());
                    view.put("scheduled", used.contains(place.id()));
                    view.put("score", round(stop.total(), 3));
                    view.put("score_breakdown", breakdown(stop));
                    return view;
                }).toList();
    }

    private static Map<String, Object> droppedView(Dropped dropped) {
        Place place = dropped.place();
        Map<String, Object> view = names(place.id(), place.name(), place.nameAr());
        view.put("code", dropped.code());
        view.put("reason", switch (dropped.code()) {
            case "CLOSED_ON_TRIP_DAYS" -> text("Closed on the days of this trip.",
                    "مغلق في أيام هذه الرحلة.");
            case "OPEN_DAYS_FULL" -> text("The days on which it is open were already full.",
                    "الأيام التي يفتح فيها كانت ممتلئة.");
            case "CLOSED_AT_ARRIVAL" -> text("It could not be visited during its opening hours.",
                    "تعذرت زيارته ضمن ساعات عمله.");
            default -> text("The day was too short for it.", "لم يتسع له وقت اليوم.");
        });
        return view;
    }

    private static Map<String, Object> start(Request request) {
        Map<String, Object> start = new LinkedHashMap<>();
        start.put("latitude", request.startLatitude());
        start.put("longitude", request.startLongitude());
        start.put("source", request.userLocation() ? "user_location" : "city_centre");
        return start;
    }

    private static Map<String, Object> preferences(
            Request request, List<String> noData) {
        Map<String, Object> view = new LinkedHashMap<>();
        view.put("days", request.days());
        view.put("start_date",
                request.startDate() == null ? null : request.startDate().toString());
        view.put("day_start", clock(minutes(request.dayStart())));
        view.put("day_end", clock(minutes(request.dayEnd())));
        view.put("budget", request.budget());
        view.put("pace", request.pace());
        view.put("stops_per_day", STOPS_PER_DAY.get(request.pace()));
        view.put("radius_km", request.radiusMeters() / 1000);
        view.put("interests", request.interests().stream().map(interest -> Map.of(
                "name", interest,
                "status", noData.contains(interest) ? "no_data" : "used"))
                .toList());
        return view;
    }

    private static void addWarnings(
            List<Map<String, Object>> warnings, Request request, List<Place> open,
            List<Scored> selected, List<Scored> scheduled,
            RoadRouteService.TravelTable travel, int perDay, Set<String> unknownHours,
            Set<String> unknownOpening, Set<String> dayDependent, List<Unlocated> unlocated,
            List<Dropped> dropped, long matching, int days, List<String> noData) {
        if (scheduled.isEmpty()) {
            boolean noLocation = open.isEmpty() && dropped.isEmpty() && !unlocated.isEmpty();
            boolean noMatch = matching == 0 && !open.isEmpty();
            warnings.add(noMatch
                    ? warning("NO_MATCHING_PLACES",
                            "No landmark here matches your interests, so no plan was made. "
                                    + "Try other interests or another city.",
                            "لا يوجد هنا معلم يناسب اهتماماتك، فلم تُعد خطة. "
                                    + "جرّب اهتمامات أخرى أو مدينة أخرى.")
                    : noLocation
                    ? warning("NO_EXACT_LOCATIONS",
                            "Landmarks are known here, but none has an exact location, so no "
                                    + "timetable was made.",
                            "توجد معالم هنا، لكن مواقعها الدقيقة غير معروفة، فلم يُعد جدول.")
                    : warning("NO_PLACES", "No landmark could be scheduled for this request.",
                            "تعذرت جدولة أي معلم لهذا الطلب."));
        } else if (!request.interests().isEmpty() && matching < perDay * request.days()
                && scheduled.size() < perDay * request.days()
                && (days < request.days() || scheduled.size() >= matching)) {
            boolean fewerDays = days < request.days();
            warnings.add(warning("INTEREST_PLACES_RAN_OUT",
                    "Only " + matching + " places here match your interests, so the plan has "
                            + (fewerDays ? days + " of " + request.days() + " days and " : "")
                            + scheduled.size() + " stops. No unrelated places were added.",
                    "الأماكن التي تناسب اهتماماتك هنا عددها " + matching + " فقط، لذلك "
                            + (fewerDays ? "أيام الخطة " + days + " من " + request.days() + "، و" : "")
                            + "عدد المحطات " + scheduled.size()
                            + ". لم تُضف أماكن لا تناسبك."));
        } else if (scheduled.size() < perDay * request.days()) {
            warnings.add(warning("SHORTER_PLAN",
                    "The plan has " + scheduled.size() + " stops instead of up to "
                            + perDay * request.days() + ".",
                    "في الخطة " + scheduled.size() + " من المحطات بدل "
                            + perDay * request.days() + " كحد أقصى."));
        }
        if (!unknownHours.isEmpty()) {
            Map<String, Object> warning = warning("CONFIRM_OPENING_HOURS",
                    "Opening hours are not known for " + unknownHours.size()
                            + " stops. Confirm them before you go.",
                    "ساعات العمل غير معروفة لعدد " + unknownHours.size()
                            + " من المحطات. تأكد منها قبل الذهاب.");
            warning.put("places", List.copyOf(unknownHours));
            warnings.add(warning);
        }
        if (!unknownOpening.isEmpty()) {
            Map<String, Object> warning = warning("OPENING_TIME_UNKNOWN",
                    "Only the closing time is known for some stops. Confirm when they open.",
                    "وقت الإغلاق فقط معروف لبعض المحطات. تأكد من وقت الفتح.");
            warning.put("places", List.copyOf(unknownOpening));
            warnings.add(warning);
        }
        if (!dayDependent.isEmpty()) {
            Map<String, Object> warning = warning("HOURS_DEPEND_ON_DAY",
                    "Some stops open only on certain days. Give a start date to check them.",
                    "بعض المحطات تفتح في أيام محددة. حدد تاريخ البداية للتحقق منها.");
            warning.put("places", List.copyOf(dayDependent));
            warnings.add(warning);
        }
        if (travel != null && !"osrm".equals(travel.source())) {
            warnings.add(warning("TRAVEL_TIMES_ESTIMATED",
                    "Road times are estimated from the distance because routing is unavailable.",
                    "أوقات الطريق تقديرية حسب المسافة لأن خدمة الطرق غير متاحة."));
        }
        if (scheduled.stream().anyMatch(stop -> duration(stop.place()).estimated())) {
            warnings.add(warning("VISIT_TIMES_ESTIMATED",
                    "Visit times are estimates by type of place.",
                    "مدة الزيارة تقديرية حسب نوع المكان."));
        }
        if (!noData.isEmpty()) {
            warnings.add(warning("INTEREST_NO_DATA",
                    "No landmark with a known location here for: " + String.join(", ", noData.stream()
                            .map(name -> INTEREST_NAMES.get(name)[0]).toList()) + ".",
                    "لا توجد هنا معالم معروفة الموقع لاهتمام: " + String.join("، ", noData.stream()
                            .map(name -> INTEREST_NAMES.get(name)[1]).toList()) + "."));
        }
        if (!selected.isEmpty()
                && selected.stream().allMatch(stop -> stop.budget() == null)) {
            warnings.add(warning("BUDGET_NO_DATA",
                    "Entry fees are not known, so your budget did not affect the choice.",
                    "رسوم الدخول غير معروفة، لذلك لم تؤثر ميزانيتك في الاختيار."));
        }
    }

    static Map<String, Object> warning(String code, String english, String arabic) {
        Map<String, Object> warning = new LinkedHashMap<>();
        warning.put("code", code);
        warning.put("message", text(english, arabic));
        return warning;
    }

    private static Map<String, String> text(String english, String arabic) {
        Map<String, String> text = new LinkedHashMap<>();
        text.put("en", english);
        text.put("ar", arabic);
        return text;
    }

    private static Map<String, Object> names(String id, String name, String nameAr) {
        Map<String, Object> view = new LinkedHashMap<>();
        view.put("id", id);
        view.put("name", name);
        view.put("name_ar", nameAr);
        return view;
    }

    private static double round(double value, int digits) {
        double factor = Math.pow(10, digits);
        return Math.round(value * factor) / factor;
    }
}

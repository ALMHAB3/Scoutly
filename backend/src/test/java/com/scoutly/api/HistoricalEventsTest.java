package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.Test;

class HistoricalEventsTest {
    @Test
    void recognisesEvents() {
        for (String name : List.of("2012 Kufra conflict", "Kufra conflict 2012",
                "2008 Kufra conflict", "Battle of Kufra", "Capture of Fort Capuzzo",
                "First Battle of Tripoli Harbor", "Siege of Tobruk", "Capture of Kufra", "Battle of Bir Hakeim",
                "Libyan Civil War (2014–2020)", "2019–20 Western Libya campaign",
                "Sabha clashes", "Operation Odyssey Dawn", "Tarhuna massacres",
                "Tajoura migrant center airstrike", "Libyan Arab Airlines Flight 1103",
                "1963 Marj earthquake", "Derna dam floods", "2012 Benghazi attack",
                "معركة القرضابية", "حرب الكفرة", "نزاع الكفرة 2012", "اشتباكات سبها",
                "الحرب الأهلية الليبية", "حصار طبرق", "زلزال المرج",
                "Combat de Benghazi (2013)", "seconde bataille de Sebha",
                "Bataille de Kikla", "Battaglia di Tobruch", "Schlacht um Tobruk")) {
            assertTrue(HistoricalEvents.isEvent(name), name);
        }
    }

    @Test
    void keepsPlacesNamedAfterEvents() {
        for (String name : List.of("Tobruk War Cemetery", "German War Memorial, Tobruk",
                "Battle of Tobruk Memorial", "Revolution Square", "Gulf of Bomba",
                "Warfalla Castle", "Kufra", "Kufra oasis", "Tower of the Flood",
                "Harb house", "ميدان الثورة", "مقبرة الحرب", "وادي حرب", "خليج البمبة",
                "النصب التذكاري لمعركة الهاني", "واحة الكفرة", "حربية",
                "Musée de la bataille de Bir Hakeim", "Cimetière de guerre de Tobrouk",
                "Musée historique de Bani Walid")) {
            assertFalse(HistoricalEvents.isEvent(name), name);
        }
        for (Map<String, Object> place : new LandmarkDataset().complete(
                List.of(), null, "", true)) {
            assertFalse(HistoricalEvents.isEvent(place), String.valueOf(place.get("name")));
        }
    }

    @Test
    void aPlaceWhoseArticleIsAboutABattleIsThatBattle() {
        String wiki = "https://en.wikipedia.org/wiki/";
        assertTrue(HistoricalEvents.isEvent(Map.of("name", "Shar al-Shatt", "wikipedia_url",
                wiki + "Battle%20and%20massacre%20at%20Shar%20al-Shatt")));
        assertFalse(HistoricalEvents.isEvent(Map.of("name", "Acroma", "wikipedia_url",
                wiki + "Knightsbridge_War_Cemetery")));
        assertFalse(HistoricalEvents.isEvent(Map.of("name", "Cyrene", "wikipedia_url",
                "https://ar.wikipedia.org/wiki/%D9%82%D9%88%D8%B1%D9%8A%D9%86%D8%A7")));
        assertFalse(HistoricalEvents.isEvent(Map.of("name", "Fort", "wikipedia_url", "100%")));
    }

    @Test
    void storedEventsAreLeftOutOfEveryLandmarkReply() {
        Map<String, Object> reply = ApiController.libyaOnly(Map.of("total_count", 2,
                "attractions", List.of(
                        Map.of("name", "2012 Kufra conflict", "latitude", 24.18, "longitude", 23.31),
                        Map.of("name", "Kufra oasis", "latitude", 24.18, "longitude", 23.31))),
                "attractions");
        assertEquals(1, ((List<?>) reply.get("attractions")).size());
        assertEquals(1, reply.get("total_count"));
    }
}

package com.scoutly.api;

import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import java.util.Objects;
import java.util.regex.Pattern;

/**
 * Tells events apart from places. The landmark provider takes entries from
 * Wikipedia, where battles, conflicts and accidents also have coordinates.
 */
final class HistoricalEvents {
    private HistoricalEvents() {}

    /** Things that can be visited even when they are named after an event. */
    private static final Pattern PLACE = words(
            "memorials?|monuments?|cemetery|cemeteries|graves?|graveyard|tombs?|mausoleum|"
                    + "museums?|statue|square|street|park|garden|mosque|church|castle|fort|"
                    + "fortress|palace|tower|gate|arch|bridge|bunkers?|tunnels?|ruins|"
                    + "shipwreck|wreck|beach|wadi|mount|mountain|oasis|"
                    + "نصب|تذكاري|تذكاريه|مقبره|مقابر|قبر|قبور|ضريح|متحف|تمثال|ميدان|ساحه|شارع|"
                    + "حديقه|مسجد|جامع|زاويه|كنيسه|قلعه|حصن|قصر|برج|باب|قوس|جسر|نفق|اطلال|حطام|"
                    + "musees?|museo|cimetiere|cimitero|friedhof|"
                    + "شاطي|وادي|جبل|عين|واحه|بيت|حوش");

    private static final Pattern EVENT = words(
            "conflicts?|battles?|wars?|clashes|skirmish(?:es)?|siege|massacres?|offensive|"
                    + "campaign|invasion|expedition|uprising|revolt|rebellion|revolution|"
                    + "insurgency|mutiny|coup|air ?strikes?|air raids?|raid on|bombings?|"
                    + "bombardment|shootings?|shootdown|attacks?|assassination|kidnappings?|"
                    + "hijacking|crisis|protests?|riots?|treaty|ceasefire|"
                    + "crash|disaster|floods?|flooding|earthquake|"
                    + "(?:capture|fall|liberation|occupation) of|action of \\d+|operation \\p{L}+|flight \\d+|"
                    + "batailles?|combats?|guerres?|battaglia|guerra|schlacht|"
                    + "معركه|معارك|حرب|حروب|نزاع|صراع|اشتباك|اشتباكات|حصار|مجزره|مذبحه|"
                    + "هجوم|هجمات|غاره|غارات|قصف|تفجير|تفجيرات|غزو|انتفاضه|تمرد|ثوره|انقلاب|"
                    + "اغتيال|اختطاف|ازمه|احتجاجات|معاهده|تحطم|كارثه|فيضان|فيضانات|زلزال|اعصار");

    /** "2012 Kufra conflict", "2019–20 Western Libya campaign". */
    private static final Pattern STARTS_WITH_YEAR =
            Pattern.compile("^(?:1[0-9]|20)\\d{2}s?\\b.*\\p{L}.*");

    static boolean isEvent(Map<?, ?> place) {
        return isEvent(place.get("name")) || isEvent(place.get("name_ar"))
                || isEvent(articleTitle(place.get("wikipedia_url")))
                || "landmark".equals(place.get("result_type")) && isEvent(place.get("label"));
    }

    /** Such as "Battle and massacre at Shar al-Shatt", stored as "Shar al-Shatt". */
    private static String articleTitle(Object url) {
        String title = Objects.toString(url, "").replaceFirst("^.*/wiki/", "");
        try {
            return URLDecoder.decode(title.replace("+", "%2B"), StandardCharsets.UTF_8);
        } catch (IllegalArgumentException ignored) {
            return title;
        }
    }

    static boolean isEvent(Object rawName) {
        if (rawName == null) return false;
        String name = LandmarkCatalogService.normalize(rawName.toString());
        if (PLACE.matcher(name).find()) {
            // "Battle of Fort Capuzzo" is still a battle; its memorial is not.
            return name.matches("(?:the )?(?:\\p{L}+ |\\d+\\p{L}* )?"
                    + "(?:battle|siege|bombardment|capture) of\\b.*")
                    && !name.matches(".*\\b(?:memorials?|monuments?|cemetery|museum)\\b.*");
        }
        return EVENT.matcher(name).find() || STARTS_WITH_YEAR.matcher(name).matches();
    }

    /** Whole words only, with the Arabic article or a joined "and". */
    private static Pattern words(String alternatives) {
        return Pattern.compile("(?<![\\p{L}\\p{N}])(?:و?(?:ال)?)(?:" + alternatives
                + ")(?![\\p{L}\\p{N}])");
    }
}

package com.scoutly.api;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Wikimedia serves thumbnails in a few widths (https://w.wiki/GHai) and refuses others. */
final class WikimediaPhotos {
    private WikimediaPhotos() {}

    private static final int[] WIDTHS =
            {20, 40, 60, 120, 250, 330, 500, 960, 1280, 1920, 3840};
    /** For smaller photos: wide enough for a card. */
    private static final int CARD_WIDTH = 500;
    /** ".../thumb/c/c7/Nalut1.jpg/266px-Nalut1.jpg", or "lossy-page1-400px-" for scans. */
    private static final Pattern THUMBNAIL = Pattern.compile(
            "^(https?://(?:upload|thumb)\\.wikimedia\\.org/.+/thumb/.+/(?:[a-z]+\\d*-)*)"
                    + "(\\d{1,5})(px-[^/]*)$");

    static boolean isRefused(String url) {
        return !served(String.valueOf(url)).equals(String.valueOf(url));
    }

    /** The address with a width that is served; other addresses stay as they are. */
    static String served(String url) {
        if (url == null) return null;
        Matcher thumbnail = THUMBNAIL.matcher(url);
        if (!thumbnail.matches()) return url;
        int width = Integer.parseInt(thumbnail.group(2));
        int best = CARD_WIDTH;
        for (int served : WIDTHS) {
            if (served == width) return url;
            // The photo itself is at least as wide as its thumbnail.
            if (served < width && served > best) best = served;
        }
        return thumbnail.group(1) + best + thumbnail.group(3);
    }
}

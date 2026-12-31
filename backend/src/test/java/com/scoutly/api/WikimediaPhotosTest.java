package com.scoutly.api;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.util.Map;
import org.junit.jupiter.api.Test;

class WikimediaPhotosTest {
    private static final String FOLDER =
            "https://upload.wikimedia.org/wikipedia/commons/thumb/c/c7/Nalut1.jpg/";

    @Test
    void aThumbnailOfAWidthThatWikimediaRefusesGetsOneThatItServes() {
        Map.of("266px-Nalut1.jpg", "500px-Nalut1.jpg",
                "400px-Nalut1.jpg", "500px-Nalut1.jpg",
                // The photo is at least that wide, so the next smaller one exists.
                "800px-Nalut1.jpg", "500px-Nalut1.jpg",
                "1024px-Nalut1.jpg", "960px-Nalut1.jpg",
                "lossy-page1-400px-Nalut1.tif.jpg", "lossy-page1-500px-Nalut1.tif.jpg",
                "298px-Nalut1.jpg?utm_source=en.wikipedia.org",
                "500px-Nalut1.jpg?utm_source=en.wikipedia.org").forEach((refused, served) -> {
                    assertTrue(WikimediaPhotos.isRefused(FOLDER + refused), refused);
                    assertEquals(FOLDER + served, WikimediaPhotos.served(FOLDER + refused));
                });
    }

    @Test
    void otherAddressesStayAsTheyAre() {
        for (String url : new String[] {FOLDER + "960px-Nalut1.jpg", FOLDER + "330px-Nalut1.jpg",
                "https://thumb.wikimedia.org/wikipedia/commons/thumb/c/c7/N.jpg/500px-N.jpg",
                "https://upload.wikimedia.org/wikipedia/commons/c/c7/266px-Nalut1.jpg",
                "https://commons.wikimedia.org/wiki/Special:FilePath/Nalut1.jpg?width=960",
                "https://example.com/thumb/a/266px-a.jpg", ""}) {
            assertFalse(WikimediaPhotos.isRefused(url), url);
            assertEquals(url, WikimediaPhotos.served(url));
        }
        assertFalse(WikimediaPhotos.isRefused(null));
        assertNull(WikimediaPhotos.served(null));
    }
}

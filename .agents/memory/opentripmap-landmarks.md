---
name: OpenTripMap landmark source
description: Provider boundary and language constraints for destination landmark discovery.
---

Landmark search, suggestions, and place records use OpenTripMap, completed by the owner's own dataset (below). A linked Wikipedia article may be queried only to obtain an image when OpenTripMap has no image; it is not a POI source. Keep Geoapify's independent airport and geocoding behavior unchanged. OpenTripMap documents English and Russian, so Arabic requests must use one consistent English card rather than mixing fields.

**Why:** The project explicitly chose OpenTripMap as its landmark provider and the official API does not offer Arabic responses. The requested Wikipedia image fallback is a narrow exception, not permission to add another POI provider.

**How to apply:** Do not restore Geoapify tourism-POI or Wikidata SPARQL calls. Keep the server-side OpenTripMap key private, retain strict provider-kind/business/location/identity/deduplication checks, and confirm OpenTripMap commercial terms before production use.

**Search and home mix:** `LibyanPlaces` maps Arabic and English names of Libyan cities and landmarks to coordinates only; it is not a landmark list to show. `FeaturedLandmarkService` fills the home mix for all cities in the background under the runtime database role. Raise `LANDMARK_CACHE_REVISION` in `ApiController` when stored replies must be rebuilt. The Wikipedia photo uses the linked article's own language, and a temporary failure is never cached as "no photo".

**Bundled dataset (requested by the owner, 2026-12-23):** `backend/src/main/resources/landmarks/libya_landmarks.json`, read by `LandmarkDataset`, holds 71 landmarks with Wikimedia Commons photos. At reply time it gives a photo to a provider landmark that has none, adds landmarks the provider does not list, and shows a landmark known to both once (same name in any alias nearby, or similar name within 600 m). It is never written to the landmark cache or database. Entries with `precision: city` have only a city's centre, so their coordinates are not sent. Left out of the owner's file: three hotels, Omar al-Mukhtar Mausoleum, Jebel Uweinat, Karamanli Mosque and That El Emad (doubtful or unsuitable photos). A photo needs its author, license and links; the detail screen shows them.

**Independent of travel:** landmark search, the attractions screen and the home landmarks never use airports, flight destinations, trips or bookings, and the airport picker lists airports only. Do not reconnect them.

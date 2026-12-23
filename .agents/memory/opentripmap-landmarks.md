---
name: OpenTripMap landmark source
description: Provider boundary and language constraints for destination landmark discovery.
---

Landmark search, suggestions, and place records use OpenTripMap. A linked Wikipedia article may be queried only to obtain an image when OpenTripMap has no image; it is not a POI source. Keep Geoapify's independent airport and geocoding behavior unchanged. OpenTripMap documents English and Russian, so Arabic requests must use one consistent English card rather than mixing fields.

**Why:** The project explicitly chose OpenTripMap as its landmark provider and the official API does not offer Arabic responses. The requested Wikipedia image fallback is a narrow exception, not permission to add another POI provider.

**How to apply:** Do not restore Geoapify tourism-POI or Wikidata SPARQL calls. Keep the server-side OpenTripMap key private, retain strict provider-kind/business/location/identity/deduplication checks, and confirm OpenTripMap commercial terms before production use.

**Search and home mix:** `LibyanPlaces` maps Arabic and English names of Libyan cities and landmarks to coordinates only; it is not a landmark list to show. `FeaturedLandmarkService` fills the home mix for all cities in the background under the runtime database role. Raise `LANDMARK_CACHE_REVISION` in `ApiController` when stored replies must be rebuilt. The Wikipedia photo uses the linked article's own language, and a temporary failure is never cached as "no photo".

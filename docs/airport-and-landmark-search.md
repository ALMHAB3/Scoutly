# Global airport and landmark search

## Data sources and coverage

- **Airport directory:** OurAirports public-domain CSV data. The import accepts only airports marked for scheduled service with a valid three-letter IATA code, four-letter ICAO code, municipality, country, and coordinates. `large_airport` is marked major; medium and small airports are marked minor. The source is updated nightly and explicitly carries no accuracy guarantee.
- **Landmarks and destination POIs:** OpenTripMap, completed by the bundled dataset `backend/src/main/resources/landmarks/libya_landmarks.json` (photos for landmarks without one, and landmarks OpenTripMap does not list; duplicates are shown once). The backend resolves destinations with OpenTripMap geoname/autosuggest, searches its radius/bounding-box endpoints, then enriches candidates with its xid details endpoint. Geoapify is retained for its existing airport/geocoding use, not landmark POI retrieval.
- **Images and metadata:** OpenTripMap image/preview, description, Wikipedia URL, and optional Wikidata ID fields. If OpenTripMap has no image, the backend requests only the linked Wikipedia page's image; if there is still none, the bundled dataset's Wikimedia Commons photo is used and credited on the detail screen. Wikimedia file-page URLs are converted to image redirects. Wikimedia serves thumbnails only in the widths listed on https://w.wiki/GHai, so a link with another width is replaced by a bundled photo of that landmark or corrected to a served width, also in stored results (`WikimediaPhotos`). Results are filtered to tourism kinds, businesses and historical event records are excluded (by name and by the title of the linked article), OpenTripMap places with neither a photo nor an article are left out of lists, the home screen and plans unless they are bundled or looked for by name, and nearby duplicate names are merged; the app's existing placeholder remains for missing images. The backend does not query Geoapify Places for landmarks or Wikidata Query Service/SPARQL.

The directory is intentionally strict about fields required by the booking picker. The import excludes records that lack an IATA/ICAO code, coordinates, city, or country rather than inventing those values. A source snapshot checked on 2026-11-01 contained 3,858 qualifying airports across 233 countries. Counts change as OurAirports data changes.

OurAirports lists airport locations; it does not provide schedules, fares, or bookable inventory. Scoutly's flight results still come from partner listings. Actual global flight offers and ticketing require a separate airline/GDS provider such as Amadeus and its own credentials, commercial terms, and booking workflow.

## Refreshing Supabase

`python3 scripts/sync-airports.py` downloads the current source files and validates the number of rows without changing the database. After reviewing the dry-run output, `python3 scripts/sync-airports.py --apply` applies the additive airport columns/indexes and upserts rows by IATA code. It never deletes existing rows. It uses the configured Supabase connection from Replit Secrets; credentials are not accepted on the command line or printed.

The API retains a legacy-column fallback if the additive migration has not been applied. The live import does not replace existing application tables or perform a full schema initialization.

## Search endpoint

`GET /api/airports/search?query={text}` returns a structured response:

```json
{
  "query": "London",
  "query_type": "city",
  "airports": [
    {
      "code": "LHR",
      "icao_code": "EGLL",
      "city": "London",
      "airport_name": "Heathrow Airport",
      "country": "United Kingdom",
      "iso_country": "GB",
      "latitude": 51.47,
      "longitude": -0.4543,
      "airport_type": "large_airport",
      "is_major": true,
      "priority": "major",
      "scheduled_service": true,
      "distance_km": null
    }
  ],
  "landmarks": [],
  "total": 1,
  "has_more": false,
  "airport_attribution": "OurAirports public-domain airport data"
}
```

### JSON Schema (normalized objects)

Airport objects use this normalized shape; `distance_km` appears when the airport is suggested for a geocoded place:

```json
{
  "type": "object",
  "required": [
    "code", "icao_code", "city", "airport_name", "country",
    "latitude", "longitude", "airport_type", "is_major", "scheduled_service"
  ],
  "properties": {
    "code": { "type": "string", "pattern": "^[A-Z]{3}$" },
    "icao_code": { "type": "string", "pattern": "^[A-Z0-9]{4}$" },
    "city": { "type": "string" },
    "airport_name": { "type": "string" },
    "country": { "type": "string" },
    "iso_country": { "type": "string", "minLength": 2, "maxLength": 2 },
    "region": { "type": "string" },
    "latitude": { "type": "number", "minimum": -90, "maximum": 90 },
    "longitude": { "type": "number", "minimum": -180, "maximum": 180 },
    "airport_type": {
      "type": "string",
      "enum": ["large_airport", "medium_airport", "small_airport"]
    },
    "is_major": { "type": "boolean" },
    "priority": { "type": "string", "enum": ["major", "minor"] },
    "scheduled_service": { "type": "boolean" },
    "keywords": { "type": "string" },
    "wikipedia_link": { "type": ["string", "null"], "format": "uri" },
    "source_provider": { "type": "string" },
    "distance_km": { "type": ["number", "null"], "minimum": 0 }
  }
}
```

## Matching behavior

1. Exact IATA or ICAO code returns that airport first.
2. Exact country name or ISO country code returns that country's scheduled-service airports, major hubs first.
3. Exact city (optionally `City, Country`) returns all matching airports, major hubs first.
4. Airport names, city names, country names, and source keywords are searched as text.
5. If there is no airport-directory match, Geoapify geocodes the text and the API returns the nearest scheduled-service airports. Landmarks are not part of airport search; `landmarks` stays an empty list for older app versions.
6. The attractions screen searches all of Libya by city or landmark name, independently of airports, trips and bookings. Its category chips map to OpenTripMap's allowed historic, natural, architecture, museum, park, and beach kinds.

Search results are suggestions only. Selecting an airport does not imply that a partner flight or airline schedule exists for it.

## Provider requests

Geoapify airport/geocoding lookup uses the configured server-side key. Do not expose it in Flutter code. Its airport-category Places lookup remains separate from landmark data:

```http
GET https://api.geoapify.com/v1/geocode/search?text=Eiffel%20Tower&format=json&apiKey={server-side-key}
GET https://api.geoapify.com/v2/places?categories=airport&filter=circle:2.2945,48.8584,5000&limit=20&apiKey={server-side-key}
```

Landmark requests use `OPENTRIPMAP_API_KEY` from the backend environment only:

```http
GET https://api.opentripmap.com/0.1/en/places/geoname?name=Rome&apikey={server-side-key}
GET https://api.opentripmap.com/0.1/en/places/radius?radius=25000&lon=12.4964&lat=41.9028&kinds=museums,castles,beaches&limit=250&format=json&apikey={server-side-key}
GET https://api.opentripmap.com/0.1/en/places/xid/N12345?apikey={server-side-key}
```

OpenTripMap documents English and Russian responses; Arabic app requests use English for the entire card rather than mixing languages. Its free tier is non-commercial (5,000 requests/day and 10 requests/second); the backend logs a warning when a commercial deployment is configured with that tier. Confirm a commercial plan with OpenTripMap before production use.

/// Links that open Google Maps: the app when it is installed, the website
/// otherwise. They need no key.
/// https://developers.google.com/maps/documentation/urls/get-started
library;

typedef MapPoint = ({double latitude, double longitude});

String _text(MapPoint point) => '${point.latitude},${point.longitude}';

/// One place with a pin, from where the customer can start navigation.
Uri googleMapsPlace(MapPoint place) =>
    Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': _text(place),
    });

/// The way by car through [stops] in their order. Without [from] it starts
/// where the customer is. Null without stops.
Uri? googleMapsRoute(List<MapPoint> stops, {MapPoint? from}) {
  if (stops.isEmpty) return null;
  return Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    if (from != null) 'origin': _text(from),
    'destination': _text(stops.last),
    if (stops.length > 1)
      'waypoints': stops.take(stops.length - 1).map(_text).join('|'),
    'travelmode': 'driving',
  });
}

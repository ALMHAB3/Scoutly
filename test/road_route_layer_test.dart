import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:scoutly/global_widgets/ui/road_route_layer.dart';

Widget _map(RoadRouteLayer layer) => MaterialApp(
      home: SizedBox(
        width: 400,
        height: 400,
        child: FlutterMap(
          options: const MapOptions(
              initialCenter: LatLng(32.89, 13.23), initialZoom: 12),
          children: [layer],
        ),
      ),
    );

List<LatLng> _drawn(WidgetTester tester) =>
    tester.widget<PolylineLayer>(find.byType(PolylineLayer)).polylines.single.points;

void main() {
  const a = LatLng(32.8872, 13.1913);
  const b = LatLng(32.8949, 13.2760);

  testWidgets('replaces the straight line with the road route',
      (tester) async {
    final road = Completer<List<(double, double)>?>();
    await tester.pumpWidget(_map(RoadRouteLayer(
      points: const [a, b],
      color: Colors.blue,
      loader: (_) => road.future,
    )));
    expect(_drawn(tester), [a, b]);

    road.complete([(32.8872, 13.1913), (32.8890, 13.2201), (32.8949, 13.2760)]);
    await tester.pumpAndSettle();
    expect(_drawn(tester), hasLength(3));
    expect(_drawn(tester)[1], const LatLng(32.8890, 13.2201));
  });

  testWidgets('keeps the straight line when routing is unavailable',
      (tester) async {
    await tester.pumpWidget(_map(RoadRouteLayer(
      points: const [a, b],
      color: Colors.blue,
      loader: (_) async => null,
    )));
    await tester.pumpAndSettle();
    expect(_drawn(tester), [a, b]);
  });
}

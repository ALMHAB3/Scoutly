import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/data/road_routes_repository.dart';

typedef RoadRouteLoader = Future<List<(double, double)>?> Function(
    List<(double, double)> points);

/// Draws a route between [points] that follows the roads. The straight line
/// is shown first and replaced as soon as the road route arrives; if routing
/// is unavailable the straight line stays.
class RoadRouteLayer extends StatefulWidget {
  final List<LatLng> points;
  final Color color;
  final double strokeWidth;
  final Color borderColor;
  final double borderStrokeWidth;

  /// Overrides the route source (tests); defaults to the Scoutly API.
  final RoadRouteLoader? loader;

  const RoadRouteLayer({
    super.key,
    required this.points,
    required this.color,
    this.strokeWidth = 4,
    this.borderColor = Colors.white,
    this.borderStrokeWidth = 2,
    this.loader,
  });

  @override
  State<RoadRouteLayer> createState() => _RoadRouteLayerState();
}

class _RoadRouteLayerState extends State<RoadRouteLayer> {
  List<LatLng>? _road;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(RoadRouteLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_samePoints(oldWidget.points, widget.points)) {
      _road = null;
      _load();
    }
  }

  static bool _samePoints(List<LatLng> a, List<LatLng> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _load() async {
    final request = ++_request;
    if (widget.points.length < 2) return;
    final loader = widget.loader ?? const RoadRoutesRepository().between;
    final route = await loader([
      for (final p in widget.points) (p.latitude, p.longitude),
    ]);
    if (!mounted || request != _request || route == null) return;
    setState(() => _road = [for (final p in route) LatLng(p.$1, p.$2)]);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.length < 2) return const SizedBox.shrink();
    return PolylineLayer(
      polylines: [
        Polyline(
          points: _road ?? widget.points,
          strokeWidth: widget.strokeWidth,
          color: widget.color,
          borderStrokeWidth: widget.borderStrokeWidth,
          borderColor: widget.borderColor,
        ),
      ],
    );
  }
}

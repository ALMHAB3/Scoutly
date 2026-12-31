import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/libya_scope.dart';
import '../../../core/services/current_location_service.dart';
import '../../../global_widgets/on_return.dart';
import '../../../global_widgets/ui/ui.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/attraction_map_viewport.dart';
import '../../../models/map_search_result.dart';
import '../view_models/places_map_view_model.dart';
import 'widgets/map_parts.dart';
import 'widgets/nearby_errors.dart';

/// Unified place map with exclusive category filters and tappable markers.
class PlacesMapScreen extends StatefulWidget {
  const PlacesMapScreen({
    super.key,
    this.selectedPlace,
    this.places = const [],
    this.create = PlacesMapViewModel.new,
  });

  final MapSearchResult? selectedPlace;
  final List<MapSearchResult> places;
  final PlacesMapViewModel Function(
      {MapSearchResult? selectedPlace, List<MapSearchResult> places}) create;

  @override
  State<PlacesMapScreen> createState() => _PlacesMapScreenState();
}

class _PlacesMapScreenState extends State<PlacesMapScreen> {
  late final _viewModel =
      widget.create(selectedPlace: widget.selectedPlace, places: widget.places);
  final _map = MapController();
  static const _cityZoom = 12.0;

  String get _language => Localizations.localeOf(context).languageCode;

  @override
  void initState() {
    super.initState();
    unawaited(_viewModel.locate());
  }

  @override
  void dispose() {
    _viewModel.dispose();
    super.dispose();
  }

  Future<void> _lookAgain() async {
    final found = await _viewModel.lookAgain();
    final here = _viewModel.myLocation;
    if (!found || here == null || !mounted) return;
    _map.move(here, _cityZoom);
    _showVisibleArea();
  }

  static MapArea _areaOf(MapCamera camera) => (
        south: camera.visibleBounds.southWest.latitude,
        west: camera.visibleBounds.southWest.longitude,
        north: camera.visibleBounds.northEast.latitude,
        east: camera.visibleBounds.northEast.longitude,
        zoom: camera.zoom,
      );

  void _onPositionChanged(MapCamera camera, bool hasGesture) => hasGesture
      ? _viewModel.moved(_areaOf(camera), language: _language)
      : _viewModel.zoomed(camera.zoom);

  void _showVisibleArea() {
    if (!mounted) return;
    unawaited(_viewModel.show(_areaOf(_map.camera), language: _language));
  }

  void _onPlaceTap(MapPlace place) {
    if (place.clusterCount == null) return _openSheet(place);
    _map.move(place.point, (_map.camera.zoom + 2).clamp(0.0, 24.0));
    _showVisibleArea();
  }

  void _openSheet(MapPlace place) => unawaited(showModalBottomSheet<void>(
        context: context,
        builder: (_) => ListenableBuilder(
          listenable: _viewModel,
          builder: (_, __) => MapPlaceSheet(
            place: place,
            isSaved: _viewModel.isSaved(place),
            onToggleSaved: () => _viewModel.toggleSaved(place),
          ),
        ),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar:
            AppBar(title: Text(AppLocalizations.of(context).placesMapTitle)),
        body: OnReturn(
          onReturn: _lookAgain,
          child: ListenableBuilder(
            listenable: _viewModel,
            builder: (context, _) {
              if (_viewModel.isLoading) {
                return const Center(child: ScoutlyLoadingIndicator());
              }
              final center = _viewModel.center;
              return center == null ? _nowhere(context) : _content(center);
            },
          ),
        ),
      );

  Widget _nowhere(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_off_rounded, color: context.uiDanger, size: 44),
            const SizedBox(height: 12),
            Text(
              locationErrorText(
                  l10n,
                  _viewModel.locationError ??
                      CurrentLocationError.unableToDetermine),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(LatLng center) => Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: center,
              initialZoom: _viewModel.selectedPlace == null ? _cityZoom : 16,
              minZoom: 5,
              cameraConstraint: CameraConstraint.containCenter(
                bounds: LibyaScope.bounds,
              ),
              onMapReady: _showVisibleArea,
              onPositionChanged: _onPositionChanged,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.scoutly.app',
              ),
              _mapCredit(),
              MarkerLayer(markers: _markers()),
              Positioned.fill(child: _notes()),
            ],
          ),
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: MapLayerBar(
                shown: _viewModel.layer, onShow: _viewModel.showLayer),
          ),
        ],
      );

  Widget _mapCredit() => Align(
        alignment: Alignment.bottomRight,
        child: InkWell(
          onTap: () =>
              launchUrl(Uri.parse('https://openstreetmap.org/copyright')),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            color: Colors.white70,
            child: const Text('© OpenStreetMap contributors',
                style: TextStyle(fontSize: 10, color: Colors.black87)),
          ),
        ),
      );

  List<Marker> _markers() {
    final selected = widget.selectedPlace;
    final me = _viewModel.myLocation;
    return [
      if (selected?.latitude != null && selected?.longitude != null)
        Marker(
          point: LatLng(selected!.latitude!, selected.longitude!),
          width: 52,
          height: 52,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _openSheet(_viewModel.markerOf(selected)),
            child:
                const Icon(Icons.location_on, color: AppColors.red, size: 48),
          ),
        ),
      if (me != null)
        Marker(point: me, width: 22, height: 22, child: const MyLocationDot()),
      for (final place in _viewModel.visible)
        Marker(
          point: place.point,
          width: 40,
          height: 40,
          child: MapPlaceMarker(place: place, onTap: () => _onPlaceTap(place)),
        ),
    ];
  }

  Widget _notes() => Column(children: [
        if (_viewModel.landmarksFailed)
          MapNote(
            message: "Couldn't load places here, tap to retry",
            button: 'Retry',
            onPressed: _showVisibleArea,
          ),
        const SizedBox(height: 120),
        if (_viewModel.locationError != null)
          MapNote(
            message: 'Location unavailable - showing Tripoli',
            button: 'Use Tripoli',
            onPressed: () => _map.move(LibyaScope.defaultCenter, _cityZoom),
          ),
        const Spacer(),
      ]);
}

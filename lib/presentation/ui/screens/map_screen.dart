// ABOUTME: Shows weighted traffic accident clusters and zoomed-in pins on the map.
// ABOUTME: Shares the dashboard filters and opens accident details from pins.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/accident_types.dart';
import 'package:saobracajke/domain/models/accident_map_cluster.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/presentation/logic/accidents_provider.dart';
import 'package:saobracajke/presentation/logic/dashboard_provider.dart';
import 'package:saobracajke/presentation/ui/widgets/map/accident_detail_sheet.dart';
import 'package:saobracajke/presentation/ui/widgets/map/glassy_fab.dart';
import 'package:saobracajke/presentation/ui/widgets/map/map_legend.dart';
import 'package:saobracajke/presentation/ui/widgets/year_department_filter.dart';
import 'package:url_launcher/url_launcher.dart';

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key, this.tileProvider, this.showBasemap = true});

  final bool showBasemap;

  @visibleForTesting
  final TileProvider? tileProvider;

  @visibleForTesting
  static MapController? testMapController;

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  static const _nationalZoom = 8.0;
  static const _pinZoom = 15.0;
  static const _clusterSize = 50.0;
  static const _pinSize = 44.0;
  static const _viewportDelay = Duration(milliseconds: 160);
  static final _countFormat = NumberFormat.decimalPattern('sr_Latn');
  static final _serbiaFit = CameraFit.bounds(
    bounds: LatLngBounds(const LatLng(41.8, 18.75), const LatLng(46.25, 23.05)),
    padding: const EdgeInsets.fromLTRB(20, 100, 20, 48),
    maxZoom: _nationalZoom,
  );

  final MapController _mapController = MapController();
  Timer? _viewportTimer;
  AccidentMapViewport? _viewport;
  AccidentMapViewport? _pendingViewport;

  @override
  void initState() {
    super.initState();
    MapScreen.testMapController = _mapController;
  }

  @override
  void dispose() {
    _viewportTimer?.cancel();
    if (identical(MapScreen.testMapController, _mapController)) {
      MapScreen.testMapController = null;
    }
    _mapController.dispose();
    super.dispose();
  }

  void _onMapReady() {
    if (mounted) _scheduleViewport(_mapController.camera);
  }

  void _onMapEvent(MapEvent event) => _scheduleViewport(event.camera);

  void _scheduleViewport(MapCamera camera) {
    if (camera.nonRotatedSize.isEmpty) return;
    final zoom = camera.zoom;
    AccidentMapBounds? bounds;
    if (zoom > _nationalZoom) {
      final visible = camera.visibleBounds;
      bounds = (
        north: visible.north,
        south: visible.south,
        east: visible.east,
        west: visible.west,
      );
    }
    // Approximate the cluster's screen width in degrees at this zoom level.
    final cellSize = zoom < _pinZoom
        ? 360 * _clusterSize / (256 * (1 << zoom.floor()))
        : null;
    final viewport = (bounds: bounds, cellSize: cellSize);
    if (viewport == _pendingViewport) return;
    _pendingViewport = viewport;
    _viewportTimer?.cancel();
    if (viewport == _viewport) return;
    _viewportTimer = Timer(
      _viewport == null ? Duration.zero : _viewportDelay,
      () {
        if (mounted) setState(() => _viewport = viewport);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = ref.watch(dashboardProvider);
    final filters = dashboard.value;
    final viewport = _viewport;
    final year = filters?.selectedYear;
    final request = viewport != null && year != null && !dashboard.isLoading
        ? accidentMapProvider((
            year: year,
            department: filters?.selectedDept,
            viewport: viewport,
          ))
        : null;
    final accidents = request == null ? null : ref.watch(request);
    final data = accidents?.asData?.value;
    final markers = data == null ? const <Marker>[] : _buildMarkers(data);
    final mapReady = viewport != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mapa Nesreća'),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _showFilterDialog,
            tooltip: 'Filteri',
            style: IconButton.styleFrom(
              minimumSize: const Size(
                AppSpacing.minTouchTarget,
                AppSpacing.minTouchTarget,
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          if (filters != null || mapReady)
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCameraFit: _serbiaFit,
                minZoom: 5.5,
                maxZoom: 18,
                onMapReady: _onMapReady,
                onMapEvent: _onMapEvent,
              ),
              children: [
                if (widget.showBasemap)
                  TileLayer(
                    tileProvider: widget.tileProvider,
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.serbiaOpenData.saobracajke',
                    panBuffer: 0,
                  ),
                MarkerLayer(markers: markers, rotate: true),
                if (widget.showBasemap)
                  SimpleAttributionWidget(
                    alignment: Alignment.bottomLeft,
                    source: const Text('OpenStreetMap contributors'),
                    onTap: () => unawaited(
                      launchUrl(
                        Uri.https('www.openstreetmap.org', '/copyright'),
                      ),
                    ),
                  ),
              ],
            ),
          Positioned(
            bottom: 20 + MediaQuery.paddingOf(context).bottom,
            left: 20,
            child: const MapLegend(),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildFilterOverlay(
              filters,
              status: _buildStatus(
                dashboard: dashboard,
                accidents: accidents,
                retry: request == null ? null : () => ref.invalidate(request),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: mapReady ? _buildMapControls() : null,
    );
  }

  Widget _buildFilterOverlay(
    DashboardState? filters, {
    required Widget status,
  }) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          0,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppTheme.surface.withValues(alpha: 0.92),
                border: Border.all(color: AppTheme.outline),
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  YearDepartmentFilter(
                    selectedYear: filters?.selectedYear,
                    availableYears: filters?.availableYears ?? const [],
                    partialYear: filters?.partialYear,
                    selectedDept: filters?.selectedDept,
                    departments: filters?.departments ?? const [],
                    onYearChanged: (year) {
                      if (year != null) {
                        unawaited(
                          ref.read(dashboardProvider.notifier).setYear(year),
                        );
                      }
                    },
                    onDepartmentChanged: (department) {
                      unawaited(
                        ref
                            .read(dashboardProvider.notifier)
                            .setDepartment(department),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  status,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatus({
    required AsyncValue<DashboardState> dashboard,
    required AsyncValue<AccidentMapContent>? accidents,
    required VoidCallback? retry,
  }) {
    if (dashboard.hasError || accidents?.hasError == true) {
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Nije moguće učitati listu nesreća.'),
          TextButton(
            onPressed: dashboard.hasError
                ? () => unawaited(ref.read(dashboardProvider.notifier).retry())
                : retry,
            child: const Text('Pokušaj ponovo'),
          ),
        ],
      );
    }
    final data = accidents?.asData?.value;
    if (data == null) {
      return const LinearProgressIndicator(semanticsLabel: 'Učitavanje mape');
    }

    final represented = data.clusters.fold<int>(
      data.pins.length,
      (sum, cluster) => sum + cluster.count,
    );
    final prefix = _viewport?.bounds == null ? 'Prikazano' : 'U ovoj oblasti';
    final displayed = _countFormat.format(represented);
    final total = _countFormat.format(dashboard.requireValue.totalAccidents);
    return Text(
      '$prefix $displayed od ukupno $total nezgoda',
      style: Theme.of(context).textTheme.labelMedium,
    );
  }

  List<Marker> _buildMarkers(AccidentMapContent data) {
    final pinsByLocation = <LatLng, List<AccidentModel>>{};
    for (final pin in data.pins) {
      (pinsByLocation[LatLng(pin.lat, pin.lng)] ??= []).add(pin);
    }
    final markers = data.clusters.map(_buildCluster).toList();
    for (final MapEntry(key: point, value: pins) in pinsByLocation.entries) {
      final single = pins.length == 1;
      final size = single ? _pinSize : _clusterSize;
      void onTapUp(TapUpDetails details) {
        // Nearby pins can overlap each other's touch targets.
        final camera = _mapController.camera;
        final offset = details.localPosition - Offset(size / 2, size / 2);
        final tap = camera.latLngToScreenOffset(point) + offset;
        var closest = pins;
        var closestDistance = offset.distanceSquared;
        for (final candidate in pinsByLocation.entries) {
          final distance = (camera.latLngToScreenOffset(candidate.key) - tap)
              .distanceSquared;
          if (distance < closestDistance) {
            closest = candidate.value;
            closestDistance = distance;
          }
        }
        _openLocation(closest);
      }

      markers.add(
        single
            ? _buildPin(point, pins.single, onTapUp)
            : _buildCountMarker(
                point,
                pins.length,
                () => _openLocation(pins),
                pinTap: onTapUp,
              ),
      );
    }
    return markers;
  }

  Marker _buildCluster(AccidentMapCluster cluster) {
    final point = LatLng(cluster.lat, cluster.lng);
    return _buildCountMarker(point, cluster.count, () {
      final zoom = math.max(_nationalZoom + 1, _mapController.camera.zoom + 2);
      _mapController.move(point, zoom);
    });
  }

  Marker _buildCountMarker(
    LatLng point,
    int count,
    VoidCallback onTap, {
    GestureTapUpCallback? pinTap,
  }) {
    final label = _countFormat.format(count);
    return Marker(
      point: point,
      width: _clusterSize,
      height: _clusterSize,
      child: Semantics(
        label: '$label nezgoda${pinTap == null ? '' : ' na ovoj lokaciji'}',
        button: true,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          onTap: pinTap == null ? onTap : null,
          onTapUp: pinTap,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.primary,
              border: Border.all(color: AppTheme.scaffoldBg, width: 2),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withValues(alpha: 0.2),
                  spreadRadius: 4,
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppTheme.onPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Marker _buildPin(
    LatLng point,
    AccidentModel accident,
    GestureTapUpCallback onTapUp,
  ) {
    return Marker(
      point: point,
      width: _pinSize,
      height: _pinSize,
      child: Semantics(
        label:
            '${accident.type}, ${accident.department}, ${_dateLabel(accident.date)}',
        button: true,
        excludeSemantics: true,
        onTap: () => _showAccidentDetails(accident),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onTapUp,
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AccidentTypes.markerColor(accident.type),
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.scaffoldBg, width: 2),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMapControls() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        GlassyFab(
          heroTag: 'zoom_in',
          semanticLabel: 'Zoom in',
          icon: Icons.add,
          onPressed: () => _moveZoom(1),
        ),
        const SizedBox(height: AppSpacing.sm),
        GlassyFab(
          heroTag: 'zoom_out',
          semanticLabel: 'Zoom out',
          icon: Icons.remove,
          onPressed: () => _moveZoom(-1),
        ),
        const SizedBox(height: AppSpacing.sm),
        GlassyFab(
          heroTag: 'recenter',
          semanticLabel: 'Center map on Serbia',
          icon: Icons.my_location,
          onPressed: () => _mapController.fitCamera(_serbiaFit),
        ),
      ],
    );
  }

  void _moveZoom(int delta) {
    final camera = _mapController.camera;
    _mapController.move(camera.center, camera.zoom + delta);
  }

  String _dateLabel(DateTime date) => '${date.day}.${date.month}.${date.year}';

  void _openLocation(List<AccidentModel> accidents) {
    if (accidents.length == 1) {
      _showAccidentDetails(accidents.single);
    } else {
      unawaited(_chooseAccident(accidents));
    }
  }

  Future<void> _chooseAccident(List<AccidentModel> accidents) async {
    final selected = await showModalBottomSheet<AccidentModel>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: accidents.length,
          itemBuilder: (context, index) {
            final accident = accidents[index];
            return ListTile(
              title: Text('Nezgoda ${accident.id}'),
              subtitle: Text('${_dateLabel(accident.date)} · ${accident.type}'),
              onTap: () => Navigator.pop(context, accident),
            );
          },
        ),
      ),
    );
    if (mounted && selected != null) _showAccidentDetails(selected);
  }

  void _showAccidentDetails(AccidentModel accident) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AccidentDetailSheet(accident: accident),
    );
  }

  void _showFilterDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Filteri'),
          content: const Text(
            'Filtere možete primeniti na početnom ekranu pomoću padajućih menija za godinu i policijsku upravu.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('U redu'),
            ),
          ],
        );
      },
    );
  }
}

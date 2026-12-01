// ABOUTME: Shows weighted traffic accident clusters and zoomed-in pins on the map.
// ABOUTME: Shares the dashboard filters and opens accident details from pins.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:saobracajke/core/formatting/serbian_format.dart';
import 'package:saobracajke/core/theme/app_spacing.dart';
import 'package:saobracajke/core/theme/app_theme.dart';
import 'package:saobracajke/domain/accident_types.dart';
import 'package:saobracajke/domain/models/accident_map_cluster.dart';
import 'package:saobracajke/domain/models/accident_model.dart';
import 'package:saobracajke/domain/repositories/traffic_repository.dart';
import 'package:saobracajke/presentation/logic/accidents_provider.dart';
import 'package:saobracajke/presentation/logic/dashboard_provider.dart';
import 'package:saobracajke/presentation/ui/widgets/map/accident_detail_sheet.dart';
import 'package:saobracajke/presentation/ui/widgets/map/accident_results_list.dart';
import 'package:saobracajke/presentation/ui/widgets/map/glassy_fab.dart';
import 'package:saobracajke/presentation/ui/widgets/map/map_legend.dart';
import 'package:saobracajke/presentation/ui/widgets/screen_guidance.dart';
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
  static final _serbiaFit = CameraFit.bounds(
    bounds: LatLngBounds(const LatLng(41.8, 18.75), const LatLng(46.25, 23.05)),
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
    maxZoom: _nationalZoom,
  );

  final MapController _mapController = MapController();
  Timer? _viewportTimer;
  AccidentMapViewport? _viewport;
  AccidentMapViewport? _pendingViewport;
  String? _station;
  int? _month;
  String? _severity;
  ({int year, String? department})? _stationScope;
  bool _showResults = false;
  AccidentFilters? _resultsFilters;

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
    final scope = year == null
        ? null
        : (year: year, department: filters?.selectedDept);
    final stations = scope == null
        ? null
        : ref.watch(accidentStationsProvider(scope));
    if (_stationScope != scope ||
        (stations?.hasValue == true &&
            !stations!.requireValue.contains(_station))) {
      _station = null;
    }
    _stationScope = scope;
    final AccidentFilters? selected = year == null
        ? null
        : (
            year: year,
            department: filters?.selectedDept,
            station: _station,
            month: _month,
            severity: _severity,
          );
    if (dashboard.isLoading || _resultsFilters != selected) {
      _resultsFilters = null;
    }
    if (_showResults && !dashboard.isLoading && selected != null) {
      _resultsFilters = selected;
    }
    final localFilters =
        _station != null || _month != null || _severity != null;
    final count = !_showResults && selected != null && localFilters
        ? ref.watch(accidentResultCountProvider(selected))
        : null;
    final request =
        !_showResults &&
            viewport != null &&
            selected != null &&
            !dashboard.isLoading
        ? accidentMapProvider((
            year: selected.year,
            department: selected.department,
            station: selected.station,
            month: selected.month,
            severity: selected.severity,
            viewport: viewport,
          ))
        : null;
    final accidents = request == null ? null : ref.watch(request);
    final data = accidents?.asData?.value;
    final markers = data == null ? const <Marker>[] : _buildMarkers(data);
    final mapReady = viewport != null;

    final scaffold = Scaffold(
      appBar: AppBar(
        title: Text(_showResults ? 'Lista nezgoda' : 'Mapa Nesreća'),
        actions: [
          const GuidanceButton(topic: GuidanceTopic.map),
          Tooltip(
            message: _showResults ? 'Prikaži mapu' : 'Prikaži listu nezgoda',
            child: TextButton.icon(
              icon: Icon(_showResults ? Icons.map_outlined : Icons.list_alt),
              onPressed: () => setState(() => _showResults = !_showResults),
              label: Text(_showResults ? 'Na mapu' : 'Lista'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.4,
            ),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const ScreenGuidance(topic: GuidanceTopic.map),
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
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.maxWidth;
                        final wide = width >= 580;
                        final optionWidth = wide
                            ? (width - AppSpacing.sm * 2) / 3
                            : (width - AppSpacing.sm) / 2;
                        return Wrap(
                          spacing: AppSpacing.sm,
                          children: [
                            _filter<String>(
                              width: wide ? optionWidth : width,
                              label: 'Stanica',
                              value: _station,
                              all: 'Sve stanice',
                              items: {
                                for (final station
                                    in stations?.asData?.value ?? <String>[])
                                  station: station,
                              },
                              onChanged: (value) =>
                                  setState(() => _station = value),
                            ),
                            _filter<int>(
                              width: optionWidth,
                              label: 'Mesec',
                              value: _month,
                              all: 'Svi meseci',
                              items: {
                                for (var month = 1; month <= 12; month++)
                                  month: const [
                                    'Januar',
                                    'Februar',
                                    'Mart',
                                    'April',
                                    'Maj',
                                    'Jun',
                                    'Jul',
                                    'Avgust',
                                    'Septembar',
                                    'Oktobar',
                                    'Novembar',
                                    'Decembar',
                                  ][month - 1],
                              },
                              onChanged: (value) =>
                                  setState(() => _month = value),
                            ),
                            _filter<String>(
                              width: optionWidth,
                              label: 'Težina',
                              value: _severity,
                              all: 'Sve težine',
                              items: {
                                for (final type in [
                                  AccidentTypes.fatalities,
                                  AccidentTypes.injuries,
                                  AccidentTypes.materialDamage,
                                ])
                                  type: AccidentTypes.displayLabel(type),
                              },
                              onChanged: (value) =>
                                  setState(() => _severity = value),
                            ),
                          ],
                        );
                      },
                    ),
                    if (stations?.hasError == true)
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(accidentStationsProvider(scope!)),
                        child: const Text('Pokušaj ponovo učitavanje stanica'),
                      ),
                    if (!_showResults)
                      _buildStatus(
                        dashboard: dashboard,
                        accidents: accidents,
                        total: localFilters
                            ? count?.asData?.value
                            : filters?.totalAccidents,
                        countError: count?.hasError ?? false,
                        retry: () {
                          if (request != null) ref.invalidate(request);
                          if (selected != null) {
                            ref.invalidate(
                              accidentResultCountProvider(selected),
                            );
                          }
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _showResults ? 1 : 0,
              children: [
                Stack(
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
                          if (widget.showBasemap && !_showResults)
                            TileLayer(
                              tileProvider: widget.tileProvider,
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName:
                                  'com.serbiaOpenData.saobracajke',
                              panBuffer: 0,
                            ),
                          MarkerLayer(markers: markers, rotate: true),
                          if (widget.showBasemap && !_showResults)
                            SimpleAttributionWidget(
                              alignment: Alignment.bottomLeft,
                              source: const Text('OpenStreetMap contributors'),
                              onTap: () => unawaited(
                                launchUrl(
                                  Uri.https(
                                    'www.openstreetmap.org',
                                    '/copyright',
                                  ),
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
                  ],
                ),
                if (_resultsFilters != null)
                  AccidentResultsList(filters: _resultsFilters!)
                else if (_showResults)
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: _buildStatus(
                      dashboard: dashboard,
                      accidents: null,
                      total: null,
                      countError: false,
                      retry: null,
                    ),
                  )
                else
                  const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: mapReady && !_showResults
          ? _buildMapControls()
          : null,
    );
    return Semantics(
      localeForSubtree: const Locale('sr', 'RS'),
      child: scaffold,
    );
  }

  Widget _filter<T>({
    required double width,
    required String label,
    required T? value,
    required String all,
    required Map<T, String> items,
    required ValueChanged<T?> onChanged,
  }) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: DropdownButtonFormField<T>(
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          isExpanded: true,
          items: [
            DropdownMenuItem<T>(value: null, child: Text(all)),
            for (final entry in items.entries)
              DropdownMenuItem<T>(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildStatus({
    required AsyncValue<DashboardState> dashboard,
    required AsyncValue<AccidentMapContent>? accidents,
    required VoidCallback? retry,
    required int? total,
    required bool countError,
  }) {
    if (dashboard.hasError || accidents?.hasError == true || countError) {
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
    if (data == null || total == null) {
      return const LinearProgressIndicator(semanticsLabel: 'Učitavanje mape');
    }

    final represented = data.clusters.fold<int>(
      data.pins.length,
      (sum, cluster) => sum + cluster.count,
    );
    final prefix = _viewport?.bounds == null ? 'Prikazano' : 'U ovoj oblasti';
    final displayed = formatCount(represented);
    final totalLabel = formatCount(total);
    return Text(
      '$prefix $displayed od ukupno $totalLabel nezgoda',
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
    final label = formatCount(count);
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
    final type = AccidentTypes.displayLabel(
      AccidentTypes.normalize(accident.type),
    );
    return Marker(
      point: point,
      width: _pinSize,
      height: _pinSize,
      child: Semantics(
        label: '$type, ${accident.department}, ${formatDate(accident.date)}',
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
          semanticLabel: 'Uvećaj mapu',
          icon: Icons.add,
          onPressed: () => _moveZoom(1),
        ),
        const SizedBox(height: AppSpacing.sm),
        GlassyFab(
          heroTag: 'zoom_out',
          semanticLabel: 'Umanji mapu',
          icon: Icons.remove,
          onPressed: () => _moveZoom(-1),
        ),
        const SizedBox(height: AppSpacing.sm),
        GlassyFab(
          heroTag: 'recenter',
          semanticLabel: 'Centriraj mapu na Srbiju',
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
            final type = AccidentTypes.displayLabel(
              AccidentTypes.normalize(accident.type),
            );
            return ListTile(
              title: Text('Nezgoda ${accident.id}'),
              subtitle: Text('${formatDate(accident.date)} · $type'),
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
}

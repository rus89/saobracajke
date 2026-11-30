// ABOUTME: Loads weighted clusters or individual pins for a map query.
// ABOUTME: Keys requests by the selected filters and the area covered by the map.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/di/repository_providers.dart';
import '../../domain/models/accident_map_cluster.dart';
import '../../domain/models/accident_model.dart';

typedef AccidentMapViewport = ({AccidentMapBounds? bounds, double? cellSize});
typedef AccidentMapQuery = ({
  int year,
  String? department,
  AccidentMapViewport viewport,
});
typedef AccidentMapContent = ({
  List<AccidentMapCluster> clusters,
  List<AccidentModel> pins,
});

final accidentMapProvider = FutureProvider.autoDispose
    .family<AccidentMapContent, AccidentMapQuery>((ref, query) async {
      final repo = ref.watch(repositoryProvider);
      final (:year, :department, viewport: (:bounds, :cellSize)) = query;
      if (cellSize != null) {
        final clusters = await repo.getAccidentMapClusters(
          year,
          department: department,
          cellSize: cellSize,
          bounds: bounds,
        );
        return (clusters: clusters, pins: const <AccidentModel>[]);
      }

      final pins = await repo.getAccidentMapPins(
        year,
        department: department,
        bounds: bounds!,
      );
      return (clusters: const <AccidentMapCluster>[], pins: pins);
    });

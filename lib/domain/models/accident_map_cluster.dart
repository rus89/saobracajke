// ABOUTME: Represents weighted accident locations and geographic map bounds.
// ABOUTME: Keeps map query results independent of the map rendering library.
typedef AccidentMapBounds = ({
  double south,
  double west,
  double north,
  double east,
});

class AccidentMapCluster {
  const AccidentMapCluster({
    required this.lat,
    required this.lng,
    required this.count,
  });

  final double lat;
  final double lng;
  final int count;
}

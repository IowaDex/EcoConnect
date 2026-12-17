import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme/app_colors.dart';
import 'batasan_boundary.dart';
import 'batasan_vector_map.dart';

/// Shared Leaflet-style map setup for EcoConnect.
///
/// Every map uses local OpenStreetMap features clipped to Barangay Batasan
/// Hills, Quezon City, and keeps the camera within the barangay's bounding box.
class BatasanHills {
  const BatasanHills._();

  /// Centre of the barangay.
  static const LatLng center = LatLng(14.6862585, 121.0993350);

  /// Opening zoom: a handful of streets, comfortably inside [bounds].
  static const double zoom = 15.5;

  /// Zoomed out just far enough to see the whole barangay.
  static const double minZoom = 14;

  /// Maximum zoom for the local vector basemap.
  static const double maxZoom = 18;

  /// The barangay outline, drawn as the map's border.
  static const List<LatLng> boundary = batasanHillsBoundary;

  /// South-west and north-east corners of the barangay boundary.
  static final LatLngBounds bounds = LatLngBounds(
    const LatLng(14.66894, 121.08337),
    const LatLng(14.69917, 121.11145),
  );

  /// Restrict the camera centre to the barangay's bounding box.
  static final LatLngBounds panBounds = bounds;

  /// Keeps the camera centre within the barangay's bounding box.
  static final CameraConstraint constraint = CameraConstraint.containCenter(
    bounds: panBounds,
  );

  /// Map options pinned to the barangay. Pass [fit] to frame a set of points,
  /// or [center]/[zoom] to open somewhere specific inside the barangay.
  static MapOptions options({
    LatLng? center,
    double zoom = BatasanHills.zoom,
    LatLngBounds? fit,
    EdgeInsets fitPadding = const EdgeInsets.all(32),
    bool interactive = true,
    void Function(TapPosition tapPosition, LatLng point)? onTap,
    VoidCallback? onMapReady,
  }) {
    return MapOptions(
      initialCenter: center ?? BatasanHills.center,
      initialZoom: zoom,
      initialCameraFit: fit == null
          ? null
          : CameraFit.bounds(bounds: fit, padding: fitPadding),
      minZoom: minZoom,
      maxZoom: maxZoom,
      backgroundColor: const Color(0xFFF4F2EC),
      cameraConstraint: constraint,
      interactionOptions: InteractionOptions(
        flags: interactive
            ? InteractiveFlag.all & ~InteractiveFlag.rotate
            : InteractiveFlag.none,
      ),
      onTap: onTap,
      onMapReady: onMapReady,
    );
  }

  /// Local OpenStreetMap features clipped to the barangay polygon.
  static Widget vectorLayer() => const BatasanVectorMapLayer();
}

/// Attribution required for the OpenStreetMap data used by the vector basemap.
class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key, this.alignment = Alignment.bottomRight});

  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: ColoredBox(
        color: Colors.white.withValues(alpha: 0.72),
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Text(
            '© OpenStreetMap contributors',
            style: TextStyle(fontSize: 8, color: AppColors.inkMuted),
          ),
        ),
      ),
    );
  }
}

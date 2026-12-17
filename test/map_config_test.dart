import 'package:eco_connect/core/utils/map_config.dart';
import 'package:eco_connect/core/utils/batasan_vector_map.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the basemap uses the local Batasan Hills vector data', () {
    expect(BatasanHills.vectorLayer(), isA<BatasanVectorMapLayer>());
  });

  test('camera panning is constrained to the barangay bounding box', () {
    expect(identical(BatasanHills.panBounds, BatasanHills.bounds), isTrue);
    expect(
      identical(
        BatasanHills.options().cameraConstraint,
        BatasanHills.constraint,
      ),
      isTrue,
    );
  });
}

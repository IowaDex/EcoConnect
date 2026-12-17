import 'package:eco_connect/core/utils/batasan_vector_map.dart';
import 'package:eco_connect/core/utils/map_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'bundled map contains clipped roads, buildings, water, and parks',
    () async {
      final source = await rootBundle.loadString(
        BatasanVectorMapData.assetPath,
      );
      final map = BatasanVectorMapData.fromGeoJson(source);

      expect(map.kindCounts.keys.toSet(), {
        'building',
        'park',
        'road',
        'water',
      });
      expect(map.polygons, isNotEmpty);
      expect(map.roads, isNotEmpty);
      expect(map.waterways, isNotEmpty);
    },
  );

  testWidgets('renders local vector layers without a tile layer', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 640,
          height: 480,
          child: FlutterMap(
            options: BatasanHills.options(),
            children: [BatasanHills.vectorLayer()],
          ),
        ),
      ),
    );
    await tester.runAsync(BatasanVectorMapLayer.loadData);
    await tester.pump();

    expect(find.byType(PolygonLayer), findsOneWidget);
    expect(find.byType(PolylineLayer), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}

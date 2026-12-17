import 'package:eco_connect/features/route/models/route_plan.dart';
import 'package:eco_connect/features/route/screens/route_map_screen.dart';
import 'package:eco_connect/core/utils/map_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('route map renders stops and the details panel', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RouteMapScreen(
          title: 'Your route map',
          stops: [
            RouteStop(name: 'Stop 1', latitude: 14.6836, longitude: 121.0970),
            RouteStop(name: 'Stop 2', latitude: 14.6850, longitude: 121.0990),
          ],
          truck: LatLng(14.6840, 121.0960),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Your route map'), findsOneWidget);
    expect(find.text('Stop 1'), findsWidgets);
    expect(find.text('Directions'), findsOneWidget);
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.options.initialCameraFit, isA<FitBounds>());
    expect(
      (map.options.initialCameraFit! as FitBounds).bounds,
      BatasanHills.bounds,
    );
  });

  testWidgets('route map shows an empty state without stops', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RouteMapScreen(title: 'Your route map', stops: []),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('No pinned stops'), findsOneWidget);
  });
}

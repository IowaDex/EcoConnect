import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class BatasanVectorMapData {
  BatasanVectorMapData({
    required this.polygons,
    required this.roads,
    required this.waterways,
    required this.kindCounts,
  });

  static const assetPath = 'assets/batasan_hills_basemap.geojson';

  final List<Polygon> polygons;
  final List<Polyline> roads;
  final List<Polyline> waterways;
  final Map<String, int> kindCounts;

  factory BatasanVectorMapData.fromGeoJson(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map ||
        decoded['type'] != 'FeatureCollection' ||
        decoded['features'] is! List) {
      throw const FormatException('The Batasan Hills vector map is invalid.');
    }

    final polygons = <Polygon>[];
    final roads = <Polyline>[];
    final waterways = <Polyline>[];
    final kindCounts = <String, int>{};
    for (final feature in decoded['features'] as List) {
      if (feature is! Map ||
          feature['geometry'] is! Map ||
          feature['properties'] is! Map) {
        throw const FormatException('A vector map feature is malformed.');
      }

      final geometry = Map<String, dynamic>.from(feature['geometry'] as Map);
      final properties = Map<String, dynamic>.from(
        feature['properties'] as Map,
      );
      final kind = properties['kind'];
      if (kind is! String) {
        throw const FormatException('A vector map feature has no kind.');
      }
      kindCounts.update(kind, (count) => count + 1, ifAbsent: () => 1);

      switch (geometry['type']) {
        case 'Polygon':
          polygons.add(_polygon(geometry['coordinates'], kind));
          break;
        case 'MultiPolygon':
          final coordinates = geometry['coordinates'];
          if (coordinates is! List || coordinates.isEmpty) {
            throw const FormatException('A multipolygon has no rings.');
          }
          polygons.addAll(coordinates.map((rings) => _polygon(rings, kind)));
          break;
        case 'LineString':
          final line = _line(geometry['coordinates']);
          if (kind == 'road') {
            roads.add(_road(line, properties['highway']));
          } else if (kind == 'water') {
            waterways.add(_waterway(line));
          } else {
            throw FormatException(
              'A line feature has unsupported kind "$kind".',
            );
          }
          break;
        case 'MultiLineString':
          final lines = geometry['coordinates'];
          if (lines is! List || lines.isEmpty) {
            throw const FormatException('A multiline has no coordinates.');
          }
          for (final rawLine in lines) {
            final line = _line(rawLine);
            if (kind == 'road') {
              roads.add(_road(line, properties['highway']));
            } else if (kind == 'water') {
              waterways.add(_waterway(line));
            } else {
              throw FormatException(
                'A multiline feature has unsupported kind "$kind".',
              );
            }
          }
          break;
        default:
          throw FormatException(
            'Unsupported vector map geometry "${geometry['type']}".',
          );
      }
    }

    if (polygons.isEmpty || roads.isEmpty) {
      throw const FormatException(
        'The Batasan Hills vector map has no buildings or roads.',
      );
    }
    return BatasanVectorMapData(
      polygons: List.unmodifiable(polygons),
      roads: List.unmodifiable(roads),
      waterways: List.unmodifiable(waterways),
      kindCounts: Map.unmodifiable(kindCounts),
    );
  }
}

class BatasanVectorMapLayer extends StatelessWidget {
  const BatasanVectorMapLayer({super.key});

  static final Future<BatasanVectorMapData> _data = _load();

  static Future<BatasanVectorMapData> loadData() => _data;

  @override
  Widget build(BuildContext context) => FutureBuilder<BatasanVectorMapData>(
    future: loadData(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Material(
            color: Theme.of(context).colorScheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('Vector map unavailable: ${snapshot.error}'),
            ),
          ),
        );
      }
      final data = snapshot.data;
      if (data == null) {
        return const Center(child: CircularProgressIndicator());
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          PolygonLayer(
            polygons: data.polygons,
            polygonCulling: true,
            polygonLabels: false,
          ),
          PolylineLayer(polylines: data.waterways, polylineCulling: true),
          PolylineLayer(polylines: data.roads, polylineCulling: true),
        ],
      );
    },
  );
}

Future<BatasanVectorMapData> _load() async {
  late final String source;
  try {
    source = await rootBundle.loadString(BatasanVectorMapData.assetPath);
  } on FlutterError {
    throw const FormatException(
      'The bundled Batasan Hills vector map could not be loaded.',
    );
  }
  return BatasanVectorMapData.fromGeoJson(source);
}

Polygon _polygon(dynamic rawRings, String kind) {
  if (rawRings is! List || rawRings.isEmpty) {
    throw const FormatException('A polygon has no rings.');
  }
  final rings = rawRings.map(_line).toList(growable: false);
  final (fill, border) = switch (kind) {
    'building' => (const Color(0xFFE9E5DD), const Color(0xFFB7B1A8)),
    'park' => (const Color(0xFFC9DDBE), const Color(0xFF91AC80)),
    'water' => (const Color(0xFFB7DCEB), const Color(0xFF83B8CC)),
    _ => throw FormatException('A polygon has unsupported kind "$kind".'),
  };
  return Polygon(
    points: rings.first,
    holePointsList: rings.length > 1 ? rings.skip(1).toList() : null,
    color: fill,
    borderColor: border,
    borderStrokeWidth: 0.35,
    isFilled: true,
  );
}

List<LatLng> _line(dynamic rawCoordinates) {
  if (rawCoordinates is! List || rawCoordinates.length < 2) {
    throw const FormatException('A vector line has too few coordinates.');
  }
  return List.unmodifiable(
    rawCoordinates.map((rawPoint) {
      if (rawPoint is! List || rawPoint.length != 2) {
        throw const FormatException('A vector coordinate is malformed.');
      }
      final longitude = rawPoint[0];
      final latitude = rawPoint[1];
      if (longitude is! num ||
          latitude is! num ||
          !longitude.isFinite ||
          !latitude.isFinite ||
          longitude < -180 ||
          longitude > 180 ||
          latitude < -90 ||
          latitude > 90) {
        throw const FormatException('A vector coordinate is invalid.');
      }
      return LatLng(latitude.toDouble(), longitude.toDouble());
    }),
  );
}

Polyline _road(List<LatLng> points, Object? highway) {
  final type = highway is String ? highway : '';
  final (color, width) = switch (type) {
    'motorway' ||
    'trunk' ||
    'primary' ||
    'primary_link' => (const Color(0xFF8A6556), 3.2),
    'secondary' ||
    'secondary_link' ||
    'tertiary' ||
    'tertiary_link' => (const Color(0xFF9A887A), 2.4),
    'residential' ||
    'unclassified' ||
    'living_street' => (const Color(0xFFB1A69A), 1.5),
    _ => (const Color(0xFFC0B9B0), 1.0),
  };
  return Polyline(
    points: points,
    color: color,
    strokeWidth: width,
    borderColor: const Color(0xFFF9F7F2),
    borderStrokeWidth: 0.45,
  );
}

Polyline _waterway(List<LatLng> points) =>
    Polyline(points: points, color: const Color(0xFF73AFC7), strokeWidth: 1.6);

# Batasan Hills vector map

The app's basemap is a local GeoJSON snapshot at
`assets/batasan_hills_basemap.geojson`. Its roads, buildings, water, and park
features are OpenStreetMap data intersected with the boundary in
`lib/core/utils/batasan_boundary.dart`; surrounding OSM features are not
included in the asset. There is no raster tile layer or white outside-mask;
outside the clipped data, the map canvas is simply empty. Routes and pins remain
separate app layers.

The extract is distributed under the Open Database License (ODbL). Keep the
OpenStreetMap attribution visible on maps.

To refresh the snapshot, install the standalone clipping-tool dependencies and
run the generator from the repository root:

```powershell
py -3.13 -m pip install -r tool/requirements-vector-map.txt
py -3.13 tool/build_batasan_vector_map.py
```

The generator reads the existing boundary source, downloads small OSM XML
extracts, clips each supported geometry to the boundary, and writes only the
intersecting features. The Flutter app renders the bundled vectors offline.

Validate the bundled data with:

```powershell
flutter test test/batasan_vector_map_test.dart
```

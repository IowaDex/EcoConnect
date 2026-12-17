import json
import logging
import re
import sys
import time
from pathlib import Path

import osm2geojson
import requests
from shapely.geometry import Polygon, mapping, shape
from shapely.validation import make_valid


ROOT = Path(__file__).resolve().parents[1]
BOUNDARY_PATH = ROOT / "lib" / "core" / "utils" / "batasan_boundary.dart"
OUTPUT_PATH = ROOT / "assets" / "batasan_hills_basemap.geojson"
OSM_MAP_URL = "https://api.openstreetmap.org/api/0.6/map"
USER_AGENT = "EcoConnectQC-vector-map/1.0 (https://github.com/IowaDex/EcoConnect)"
REQUEST_PAUSE_SECONDS = 1
QUERY_PADDING = 0.001
CELL_OVERLAP = 0.00015

logging.basicConfig(level=logging.CRITICAL)


def load_boundary():
    source = BOUNDARY_PATH.read_text(encoding="utf-8")
    coordinates = [
        (float(longitude), float(latitude))
        for latitude, longitude in re.findall(
            r"LatLng\(\s*([-0-9.]+)\s*,\s*([-0-9.]+)\s*\)", source
        )
    ]
    if len(coordinates) < 4:
        raise ValueError(f"No usable boundary ring found in {BOUNDARY_PATH}")
    boundary = Polygon(coordinates)
    if not boundary.is_valid:
        boundary = make_valid(boundary)
    if boundary.is_empty or boundary.geom_type not in ("Polygon", "MultiPolygon"):
        raise ValueError("The Batasan Hills boundary is not a polygon.")
    return boundary


def split_bounds(bounds, depth):
    west, south, east, north = bounds
    middle_lon = (west + east) / 2
    middle_lat = (south + north) / 2
    overlap = CELL_OVERLAP if depth == 0 else CELL_OVERLAP / (2**depth)
    return [
        (west, south, middle_lon + overlap, middle_lat + overlap),
        (middle_lon - overlap, south, east, middle_lat + overlap),
        (west, middle_lat - overlap, middle_lon + overlap, north),
        (middle_lon - overlap, middle_lat - overlap, east, north),
    ]


def fetch_geojson(bounds, depth=0):
    time.sleep(REQUEST_PAUSE_SECONDS)
    response = requests.get(
        OSM_MAP_URL,
        params={"bbox": ",".join(f"{coordinate:.7f}" for coordinate in bounds)},
        headers={"User-Agent": USER_AGENT},
        timeout=120,
    )
    if response.status_code == 400 and "too many nodes" in response.text.lower():
        if depth >= 5:
            response.raise_for_status()
        features = []
        for child_bounds in split_bounds(bounds, depth):
            features.extend(fetch_geojson(child_bounds, depth + 1))
        return features
    response.raise_for_status()

    converted = osm2geojson.xml2geojson(response.text)
    return converted.get("features", [])


def feature_kind(tags, geometry_type):
    if geometry_type in ("LineString", "MultiLineString") and tags.get("highway"):
        return "road"
    if geometry_type in ("Polygon", "MultiPolygon"):
        if tags.get("building") and tags["building"] != "no":
            return "building"
        if (
            tags.get("natural") == "water"
            or tags.get("waterway") in ("riverbank", "dock")
            or tags.get("landuse") in ("reservoir", "basin")
            or tags.get("water")
        ):
            return "water"
        if (
            tags.get("leisure")
            in ("park", "garden", "playground", "nature_reserve")
            or tags.get("landuse") in ("forest", "grass", "recreation_ground", "park")
            or tags.get("natural") in ("wood", "scrub", "grassland")
        ):
            return "park"
    if geometry_type in ("LineString", "MultiLineString") and tags.get("waterway"):
        return "water"
    return None


def select_geometry(geometry, kind, linear):
    expected = ("LineString", "MultiLineString") if linear else (
        "Polygon",
        "MultiPolygon",
    )

    def collect(current):
        if current.geom_type in expected:
            return [current]
        if current.geom_type == "GeometryCollection":
            return [part for item in current.geoms for part in collect(item)]
        if current.geom_type.startswith("Multi"):
            return [part for item in current.geoms for part in collect(item)]
        return []

    parts = collect(geometry)
    if not parts:
        return None
    if len(parts) == 1:
        return parts[0]
    from shapely.geometry import MultiLineString, MultiPolygon

    return MultiLineString(parts) if linear else MultiPolygon(parts)


def clip_feature(feature, boundary):
    properties = feature.get("properties") or {}
    tags = properties.get("tags") or {}
    geometry_data = feature.get("geometry")
    if not geometry_data:
        return None

    kind = feature_kind(tags, geometry_data.get("type", ""))
    if kind is None:
        return None

    source_geometry = shape(geometry_data)
    if source_geometry.is_empty:
        return None
    clipped = source_geometry.intersection(boundary)
    if clipped.is_empty:
        return None
    is_linear = geometry_data["type"] in ("LineString", "MultiLineString")
    clipped = select_geometry(clipped, kind, is_linear)
    if clipped is None or clipped.is_empty:
        return None

    osm_id = properties.get("id")
    osm_type = properties.get("type")
    output_properties = {
        "kind": kind,
        "osm_type": osm_type,
        "osm_id": osm_id,
    }
    for key in ("name", "highway", "building", "waterway", "natural", "landuse", "leisure"):
        if tags.get(key) is not None:
            output_properties[key] = tags[key]

    return {
        "type": "Feature",
        "id": f"{osm_type}/{osm_id}",
        "geometry": mapping(clipped),
        "properties": output_properties,
    }


def main():
    boundary = load_boundary()
    west, south, east, north = boundary.bounds
    padded = (
        west - QUERY_PADDING,
        south - QUERY_PADDING,
        east + QUERY_PADDING,
        north + QUERY_PADDING,
    )
    middle_lon = (padded[0] + padded[2]) / 2
    middle_lat = (padded[1] + padded[3]) / 2
    cells = [
        (padded[0], padded[1], middle_lon, middle_lat),
        (middle_lon, padded[1], padded[2], middle_lat),
        (padded[0], middle_lat, middle_lon, padded[3]),
        (middle_lon, middle_lat, padded[2], padded[3]),
    ]

    raw_features = []
    for cell in cells:
        raw_features.extend(fetch_geojson(cell))

    by_id = {}
    for feature in raw_features:
        properties = feature.get("properties") or {}
        key = (properties.get("type"), properties.get("id"))
        if key[0] is not None and key[1] is not None:
            by_id[key] = feature

    clipped_features = []
    for feature in by_id.values():
        clipped = clip_feature(feature, boundary)
        if clipped is not None:
            clipped_features.append(clipped)

    clipped_features.sort(
        key=lambda feature: (
            feature["properties"]["kind"],
            feature["properties"]["osm_type"],
            feature["properties"]["osm_id"],
        )
    )
    if not clipped_features:
        raise RuntimeError("The OSM extract contained no features inside the boundary.")

    collection = {
        "type": "FeatureCollection",
        "name": "Batasan Hills clipped OSM basemap",
        "source": "OpenStreetMap",
        "copyright": "© OpenStreetMap contributors",
        "license": "ODbL-1.0",
        "clipped_to": str(BOUNDARY_PATH.relative_to(ROOT)),
        "features": clipped_features,
    }
    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT_PATH.write_text(
        json.dumps(collection, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )

    counts = {}
    for feature in clipped_features:
        kind = feature["properties"]["kind"]
        counts[kind] = counts.get(kind, 0) + 1
    print(
        f"Wrote {len(clipped_features)} clipped OSM features "
        f"({counts}) to {OUTPUT_PATH.relative_to(ROOT)}"
    )


if __name__ == "__main__":
    try:
        main()
    except requests.RequestException as error:
        print(f"OSM download failed: {error}", file=sys.stderr)
        sys.exit(1)

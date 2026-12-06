using System;
using System.Collections.Generic;
using Newtonsoft.Json.Linq;
using UnityEngine;

namespace GTArus.Map
{
    /// <summary>
    /// Runtime representation of the existing GTArus OSM export.
    /// Coordinates retain the original local metre-space: JSON [x,z] maps to Unity [x,0,z].
    /// No map geometry is regenerated or approximated here.
    /// </summary>
    public sealed class StreetMapData
    {
        public const float TileSize = 48f;
        public string CityName { get; private set; }
        public readonly List<Road> Roads = new List<Road>();
        public readonly List<Road> DriveRoads = new List<Road>();
        public readonly List<Building> Buildings = new List<Building>();
        public readonly List<Area> GreenAreas = new List<Area>();
        public readonly List<Area> WaterAreas = new List<Area>();
        public Road SpawnRoad { get; private set; }
        public float SpawnDistance { get; private set; }
        public float SpawnSide { get; private set; }

        readonly Dictionary<long, List<Road>> roadTiles = new Dictionary<long, List<Road>>();
        readonly Dictionary<long, List<Building>> buildingTiles = new Dictionary<long, List<Building>>();
        readonly Dictionary<long, List<Area>> greenTiles = new Dictionary<long, List<Area>>();
        readonly Dictionary<long, List<Area>> waterTiles = new Dictionary<long, List<Area>>();
        readonly Dictionary<long, List<Road>> collisionRoadTiles = new Dictionary<long, List<Road>>();

        public sealed class Road
        {
            public float X, Z, U, V, Width, Length, Dx, Dz;
            public bool Drive, Bridge;
            public string Kind, Surface;
            public Vector3 Start => new Vector3(X, 0f, Z);
            public Vector3 End => new Vector3(U, 0f, V);
            public float Heading => Mathf.Atan2(Dx, Dz) * Mathf.Rad2Deg;
            public Vector3 Point(float distance, float side)
                => new Vector3(X + Dx * distance + Dz * side, 0f,
                               Z + Dz * distance - Dx * side);
            internal Road(JArray a)
            {
                X = Number(a, 0); Z = Number(a, 1); U = Number(a, 2); V = Number(a, 3);
                Width = Number(a, 4); Drive = Number(a, 5) == 1f;
                if (Drive) Width = Mathf.Max(3f, Width * .82f);
                Kind = a.Count > 6 ? (string)a[6] ?? "" : "";
                Surface = a.Count > 7 ? (string)a[7] ?? "" : "";
                Bridge = a.Count > 8 && Number(a, 8) == 1f;
                float dx = U - X, dz = V - Z;
                Length = Mathf.Sqrt(dx * dx + dz * dz);
                if (Length > 0.0001f) { Dx = dx / Length; Dz = dz / Length; }
            }
        }

        public sealed class Building
        {
            public Vector2[] Footprint;
            public float Height, MinX, MinZ, MaxX, MaxZ;
            public string Kind, Roof, Material;
            internal Building(JObject obj)
            {
                Height = (float?)obj["h"] ?? 0f;
                Kind = (string)obj["k"] ?? "";
                Roof = (string)obj["roof"] ?? "flat";
                Material = (string)obj["material"] ?? "";
                JArray points = obj["p"] as JArray ?? throw new FormatException("Building has no footprint");
                if (points.Count < 3) throw new FormatException("Building footprint has fewer than 3 points");
                Footprint = new Vector2[points.Count];
                MinX = MinZ = float.PositiveInfinity;
                MaxX = MaxZ = float.NegativeInfinity;
                for (int i = 0; i < points.Count; i++)
                {
                    float x = Number(points[i] as JArray, 0), z = Number(points[i] as JArray, 1);
                    Footprint[i] = new Vector2(x, z);
                    MinX = Mathf.Min(MinX, x); MaxX = Mathf.Max(MaxX, x);
                    MinZ = Mathf.Min(MinZ, z); MaxZ = Mathf.Max(MaxZ, z);
                }
            }
        }

        public sealed class Area
        {
            public Vector2[] Polygon;
            public string Kind;
            internal Area(JObject obj)
            {
                Kind = (string)obj["k"] ?? "";
                JArray points = obj["p"] as JArray;
                if (points == null || points.Count < 3) throw new FormatException("Area polygon is invalid");
                Polygon = new Vector2[points.Count];
                for (int i = 0; i < points.Count; i++)
                    Polygon[i] = new Vector2(Number(points[i] as JArray, 0), Number(points[i] as JArray, 1));
            }
        }

        public static StreetMapData Parse(string json)
        {
            if (string.IsNullOrWhiteSpace(json)) throw new ArgumentException("City JSON is empty", nameof(json));
            JObject root = JObject.Parse(json);
            var map = new StreetMapData { CityName = (string)root["city"] ?? "City" };
            JArray roads = root["roads"] as JArray ?? throw new FormatException("City JSON has no roads array");
            foreach (JToken token in roads)
            {
                JArray row = token as JArray;
                if (row == null || row.Count < 6) throw new FormatException("Invalid road record");
                var road = new Road(row);
                if (road.Length < .4f) continue;
                map.Roads.Add(road);
                map.Add(map.roadTiles, Key(Cell((road.X + road.U) * .5f), Cell((road.Z + road.V) * .5f)), road);
                if (!road.Drive) continue;
                map.DriveRoads.Add(road);
                int minX = Cell(Mathf.Min(road.X, road.U) - road.Width * .5f - 3f);
                int maxX = Cell(Mathf.Max(road.X, road.U) + road.Width * .5f + 3f);
                int minZ = Cell(Mathf.Min(road.Z, road.V) - road.Width * .5f - 3f);
                int maxZ = Cell(Mathf.Max(road.Z, road.V) + road.Width * .5f + 3f);
                for (int x = minX; x <= maxX; x++)
                    for (int z = minZ; z <= maxZ; z++)
                        map.Add(map.collisionRoadTiles, Key(x, z), road);
            }

            JArray buildings = root["buildings"] as JArray ?? new JArray();
            foreach (JToken token in buildings)
            {
                var obj = token as JObject;
                if (obj == null) throw new FormatException("Invalid building record");
                var building = new Building(obj);
                map.Buildings.Add(building);
                // Index every occupied cell, not just the footprint centre: large blocks can
                // span several 48 m tiles and must remain collidable from every approach.
                for (int tx = Cell(building.MinX); tx <= Cell(building.MaxX); tx++)
                    for (int tz = Cell(building.MinZ); tz <= Cell(building.MaxZ); tz++)
                        map.Add(map.buildingTiles, Key(tx, tz), building);
            }
            map.LoadAreas(root["green"] as JArray, map.GreenAreas, map.greenTiles);
            map.LoadAreas(root["water"] as JArray, map.WaterAreas, map.waterTiles);
            map.SelectSpawn();
            return map;
        }

        public bool IsInWater(float x, float z) => ContainsAny(waterTiles, x, z);
        public bool IsInGreenArea(float x, float z) => ContainsAny(greenTiles, x, z);

        public bool IsBlocked(float x, float z, float radius)
        {
            int minX = Cell(x - radius), maxX = Cell(x + radius);
            int minZ = Cell(z - radius), maxZ = Cell(z + radius);
            for (int tx = minX; tx <= maxX; tx++)
                for (int tz = minZ; tz <= maxZ; tz++)
                {
                    // Road surfaces are queried separately by IsOnDriveway. Treating the
                    // carriageway as a solid obstacle would reject every legal vehicle spawn.
                    if (buildingTiles.TryGetValue(Key(tx, tz), out var buildings))
                        foreach (Building building in buildings)
                            if (x + radius >= building.MinX && x - radius <= building.MaxX &&
                                z + radius >= building.MinZ && z - radius <= building.MaxZ &&
                                (PointInPolygon(x, z, building.Footprint) ||
                                 PolygonDistanceSquared(x, z, building.Footprint) < radius * radius))
                                return true;
                }
            return false;
        }

        public bool IsOnDriveway(float x, float z, float margin = 0f)
        {
            int cx = Cell(x), cz = Cell(z);
            for (int tx = cx - 1; tx <= cx + 1; tx++)
                for (int tz = cz - 1; tz <= cz + 1; tz++)
                    if (collisionRoadTiles.TryGetValue(Key(tx, tz), out var roads))
                        foreach (Road road in roads)
                            if (DistanceToSegmentSquared(x, z, road) <= Square(road.Width * .5f + margin))
                                return true;
            return false;
        }

        void LoadAreas(JArray source, List<Area> output, Dictionary<long, List<Area>> index)
        {
            if (source == null) return;
            foreach (JToken token in source)
            {
                var obj = token as JObject;
                if (obj == null) throw new FormatException("Invalid area record");
                var area = new Area(obj);
                output.Add(area);
                float minX = float.PositiveInfinity, minZ = float.PositiveInfinity;
                float maxX = float.NegativeInfinity, maxZ = float.NegativeInfinity;
                foreach (Vector2 p in area.Polygon)
                { minX = Mathf.Min(minX, p.x); maxX = Mathf.Max(maxX, p.x); minZ = Mathf.Min(minZ, p.y); maxZ = Mathf.Max(maxZ, p.y); }
                for (int x = Cell(minX); x <= Cell(maxX); x++)
                    for (int z = Cell(minZ); z <= Cell(maxZ); z++) Add(index, Key(x, z), area);
            }
        }

        bool ContainsAny(Dictionary<long, List<Area>> index, float x, float z)
        {
            if (!index.TryGetValue(Key(Cell(x), Cell(z)), out var areas)) return false;
            foreach (Area area in areas) if (PointInPolygon(x, z, area.Polygon)) return true;
            return false;
        }

        void SelectSpawn()
        {
            Road best = null; float bestDistance = float.PositiveInfinity, bestT = 0f, bestSide = 0f;
            foreach (Road road in DriveRoads)
            {
                if (road.Width < 6f || road.Length < 22f) continue;
                float t = 2.5f;
                for (int side = -1; side <= 1; side += 2)
                {
                    float offset = side * (road.Width * .5f - .65f);
                    Vector3 point = road.Point(t, offset);
                    bool clear = true;
                    for (float d = t; d <= road.Length + 4f; d += 1.2f)
                        if (IsBlocked(point.x + road.Dx * (d - t), point.z + road.Dz * (d - t), .6f))
                        { clear = false; break; }
                    if (!clear) continue;
                    float distance = point.x * point.x + point.z * point.z;
                    if (distance < bestDistance) { bestDistance = distance; best = road; bestT = t; bestSide = offset; }
                }
            }
            if (best == null)
                foreach (Road road in DriveRoads)
                    if (road.Length > 10f && !IsBlocked(road.Point(3f, 0f).x, road.Point(3f, 0f).z, .5f))
                    { best = road; bestT = 3f; break; }
            if (best == null) throw new InvalidOperationException("No valid Arzamas city spawn found");
            SpawnRoad = best; SpawnDistance = bestT; SpawnSide = bestSide;
        }

        static float DistanceToSegmentSquared(float x, float z, Road road)
        {
            float t = Mathf.Clamp((x - road.X) * road.Dx + (z - road.Z) * road.Dz, 0f, road.Length);
            float dx = x - road.Point(t, 0f).x, dz = z - road.Point(t, 0f).z;
            return dx * dx + dz * dz;
        }

        static float PolygonDistanceSquared(float x, float z, Vector2[] polygon)
        {
            float best = float.PositiveInfinity;
            for (int i = 0, j = polygon.Length - 1; i < polygon.Length; j = i++)
            {
                Vector2 a = polygon[j], b = polygon[i], d = b - a;
                float t = d.sqrMagnitude < 1e-8f ? 0f : Mathf.Clamp01(Vector2.Dot(new Vector2(x, z) - a, d) / d.sqrMagnitude);
                best = Mathf.Min(best, (new Vector2(x, z) - (a + d * t)).sqrMagnitude);
            }
            return best;
        }

        static bool PointInPolygon(float x, float z, Vector2[] polygon)
        {
            bool inside = false;
            for (int i = 0, j = polygon.Length - 1; i < polygon.Length; j = i++)
            {
                Vector2 a = polygon[i], b = polygon[j];
                if ((a.y > z) != (b.y > z) &&
                    x < (b.x - a.x) * (z - a.y) / (b.y - a.y) + a.x) inside = !inside;
            }
            return inside;
        }

        static float Number(JArray row, int index) => row[index].Value<float>();
        static long Key(int x, int z) => ((long)x << 32) ^ (uint)z;
        static int Cell(float value) => Mathf.FloorToInt(value / TileSize);
        static float Square(float value) => value * value;
        static void Add<T>(Dictionary<long, List<T>> dict, long key, T value)
        { if (!dict.TryGetValue(key, out var list)) dict[key] = list = new List<T>(); list.Add(value); }
    }
}

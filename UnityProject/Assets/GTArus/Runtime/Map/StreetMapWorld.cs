using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using UnityEngine;
using UnityEngine.Networking;
using UnityEngine.Rendering;

namespace GTArus.Map
{
    /// <summary>
    /// Loads the staged, original Arzamas OSM export and builds static URP meshes in
    /// 48 m chunks. Buildings are extruded from their real footprints; roads preserve
    /// their imported centreline and width. No procedural substitute city is created.
    /// </summary>
    public sealed class StreetMapWorld : MonoBehaviour
    {
        [Header("Required URP materials")]
        [SerializeField] Material asphalt;
        [SerializeField] Material pavement;
        [SerializeField] Material building;
        [SerializeField] Material grass;
        [SerializeField] Material water;
        [SerializeField] Transform focusTarget;
        [SerializeField, Range(2, 8)] int activeTileRadius = 4;

        public StreetMapData Data { get; private set; }
        public bool IsReady { get; private set; }
        public event Action<StreetMapData> OnMapReady;
        public event Action<string> OnMapError;

        sealed class MeshBuffer
        {
            public readonly List<Vector3> Vertices = new List<Vector3>();
            public readonly List<int> Triangles = new List<int>();

            public void Triangle(Vector3 a, Vector3 b, Vector3 c)
            {
                int start = Vertices.Count;
                Vertices.Add(a); Vertices.Add(b); Vertices.Add(c);
                Triangles.Add(start); Triangles.Add(start + 1); Triangles.Add(start + 2);
            }

            public Mesh Build(string meshName)
            {
                if (Vertices.Count == 0) return null;
                var mesh = new Mesh { name = meshName, indexFormat = IndexFormat.UInt32 };
                mesh.SetVertices(Vertices);
                mesh.SetTriangles(Triangles, 0, true);
                mesh.RecalculateNormals();
                mesh.RecalculateBounds();
                return mesh;
            }
        }

        sealed class Tile
        {
            public readonly MeshBuffer Ground = new MeshBuffer();
            public readonly MeshBuffer Roads = new MeshBuffer();
            public readonly MeshBuffer Sidewalks = new MeshBuffer();
            public readonly MeshBuffer[] BuildingStyles = CreateBuffers(5);
            public readonly MeshBuffer Windows = new MeshBuffer();
            public readonly MeshBuffer Balconies = new MeshBuffer();
            public readonly MeshBuffer Green = new MeshBuffer();
            public readonly MeshBuffer Water = new MeshBuffer();
            public Mesh GroundMesh, RoadMesh, SidewalkMesh, WindowsMesh, BalconiesMesh, GreenMesh, WaterMesh;
            public readonly Mesh[] BuildingStyleMeshes = new Mesh[5];

            static MeshBuffer[] CreateBuffers(int count)
            {
                var buffers = new MeshBuffer[count];
                for (int i = 0; i < count; i++) buffers[i] = new MeshBuffer();
                return buffers;
            }
        }

        readonly Dictionary<Vector2Int, Tile> tiles = new Dictionary<Vector2Int, Tile>();
        readonly Dictionary<Vector2Int, GameObject> liveTiles = new Dictionary<Vector2Int, GameObject>();
        readonly List<Mesh> ownedMeshes = new List<Mesh>();
        readonly List<Material> ownedMaterials = new List<Material>();
        readonly Material[] facadeMaterials = new Material[5];
        Material windowMaterial, balconyMaterial;
        Vector2Int lastFocusTile = new Vector2Int(int.MinValue, int.MinValue);

        void Start()
        {
            ValidateMaterials();
            StartCoroutine(LoadArzamas());
        }

        public void SetFocusTarget(Transform target)
        {
            focusTarget = target;
            lastFocusTile = new Vector2Int(int.MinValue, int.MinValue);
        }

        void Update()
        {
            if (!IsReady || focusTarget == null) return;
            Vector2Int current = new Vector2Int(
                Mathf.FloorToInt(focusTarget.position.x / StreetMapData.TileSize),
                Mathf.FloorToInt(focusTarget.position.z / StreetMapData.TileSize));
            if (current == lastFocusTile && liveTiles.Count > 0) return;
            lastFocusTile = current;
            StreamTiles(current);
        }

        void StreamTiles(Vector2Int centre)
        {
            var remove = new List<Vector2Int>();
            foreach (KeyValuePair<Vector2Int, GameObject> entry in liveTiles)
                if (Mathf.Abs(entry.Key.x - centre.x) > activeTileRadius ||
                    Mathf.Abs(entry.Key.y - centre.y) > activeTileRadius)
                    remove.Add(entry.Key);
            foreach (Vector2Int key in remove)
            {
                Destroy(liveTiles[key]);
                liveTiles.Remove(key);
            }

            for (int x = centre.x - activeTileRadius; x <= centre.x + activeTileRadius; x++)
                for (int z = centre.y - activeTileRadius; z <= centre.y + activeTileRadius; z++)
                {
                    var key = new Vector2Int(x, z);
                    if (liveTiles.ContainsKey(key) || !tiles.TryGetValue(key, out Tile tile)) continue;
                    liveTiles.Add(key, CreateTileObjects(key, tile));
                }
        }

        void OnDestroy()
        {
            foreach (Mesh mesh in ownedMeshes)
                if (mesh != null) Destroy(mesh);
            ownedMeshes.Clear();
            foreach (Material material in ownedMaterials)
                if (material != null) Destroy(material);
            ownedMaterials.Clear();
        }

        void ValidateMaterials()
        {
            if (asphalt == null || pavement == null || building == null || grass == null || water == null)
                throw new InvalidOperationException("Assign all five GTArus URP city materials before loading the map.");

            Color[] palette =
            {
                new Color(.67f, .65f, .60f), new Color(.76f, .69f, .57f),
                new Color(.55f, .36f, .29f), new Color(.48f, .58f, .64f),
                new Color(.72f, .72f, .68f)
            };
            for (int i = 0; i < palette.Length; i++)
            {
                Material material = new Material(building) { name = "GTArus_Facade_" + i, color = palette[i] };
                if (material.HasProperty("_BaseColor")) material.SetColor("_BaseColor", palette[i]);
                facadeMaterials[i] = material;
                ownedMaterials.Add(material);
            }
            windowMaterial = MakeDetailMaterial("GTArus_Window_Glass", new Color(.055f, .12f, .17f));
            balconyMaterial = MakeDetailMaterial("GTArus_Balcony_Trim", new Color(.30f, .29f, .27f));
        }

        Material MakeDetailMaterial(string materialName, Color tint)
        {
            Material material = new Material(building) { name = materialName, color = tint };
            if (material.HasProperty("_BaseColor")) material.SetColor("_BaseColor", tint);
            ownedMaterials.Add(material);
            return material;
        }

        IEnumerator LoadArzamas()
        {
            string path = Path.Combine(Application.streamingAssetsPath, "GTArus/street/city.json");
            using (UnityWebRequest request = UnityWebRequest.Get(path))
            {
                yield return request.SendWebRequest();
                if (request.result != UnityWebRequest.Result.Success)
                {
                    OnMapError?.Invoke("Could not load original Arzamas OSM data: " + request.error);
                    yield break;
                }

                try
                {
                    Data = StreetMapData.Parse(request.downloadHandler.text);
                    BuildCityMeshes(Data);
                    IsReady = true;
                    Debug.Log($"GTArus Arzamas loaded: {Data.Roads.Count} road segments, {Data.Buildings.Count} buildings.");
                    OnMapReady?.Invoke(Data);
                }
                catch (Exception exception)
                {
                    OnMapError?.Invoke("Arzamas map import failed: " + exception.Message);
                    Debug.LogException(exception);
                }
            }
        }

        void BuildCityMeshes(StreetMapData map)
        {
            tiles.Clear();
            foreach (StreetMapData.Road road in map.Roads)
            {
                Vector3 midpoint = (road.Start + road.End) * .5f;
                Tile tile = GetTile(midpoint.x, midpoint.z);
                AddRoad(road.Drive ? tile.Roads : tile.Sidewalks, road);
            }
            foreach (StreetMapData.Road walkway in map.WalkRoads)
            {
                Vector3 midpoint = (walkway.Start + walkway.End) * .5f;
                AddRoad(GetTile(midpoint.x, midpoint.z).Sidewalks, walkway);
            }

            foreach (StreetMapData.Building house in map.Buildings)
            {
                float x = (house.MinX + house.MaxX) * .5f;
                float z = (house.MinZ + house.MaxZ) * .5f;
                Tile tile = GetTile(x, z);
                int style = GetBuildingStyle(house);
                AddBuilding(tile.BuildingStyles[style % tile.BuildingStyles.Length], house);
                AddWindows(tile.Windows, house, style);
                if (style % 3 != 0) AddBalconies(tile.Balconies, house, style);
                AddRoofDetails(tile.Balconies, house, style);
            }

            foreach (StreetMapData.Area area in map.GreenAreas)
                AddArea(GetTile(Centre(area.Polygon).x, Centre(area.Polygon).y).Green, area.Polygon, .005f);
            foreach (StreetMapData.Area area in map.WaterAreas)
                AddArea(GetTile(Centre(area.Polygon).x, Centre(area.Polygon).y).Water, area.Polygon, -.025f);

            foreach (KeyValuePair<Vector2Int, Tile> entry in tiles)
                AddGround(entry.Value.Ground, entry.Key);

            // Geometry buffers are retained for deterministic streaming; only nearby
            // 48 m chunks are instantiated as GameObjects around the active player.
        }

        Tile GetTile(float x, float z)
        {
            var key = new Vector2Int(Mathf.FloorToInt(x / StreetMapData.TileSize),
                                     Mathf.FloorToInt(z / StreetMapData.TileSize));
            if (!tiles.TryGetValue(key, out Tile tile))
                tiles[key] = tile = new Tile();
            return tile;
        }

        static Vector2 Centre(Vector2[] polygon)
        {
            Vector2 sum = Vector2.zero;
            foreach (Vector2 point in polygon) sum += point;
            return sum / polygon.Length;
        }

        static void AddGround(MeshBuffer mesh, Vector2Int tile)
        {
            float x = tile.x * StreetMapData.TileSize;
            float z = tile.y * StreetMapData.TileSize;
            Vector3 a = new Vector3(x, -.06f, z);
            Vector3 b = new Vector3(x, -.06f, z + StreetMapData.TileSize);
            Vector3 c = new Vector3(x + StreetMapData.TileSize, -.06f, z + StreetMapData.TileSize);
            Vector3 d = new Vector3(x + StreetMapData.TileSize, -.06f, z);
            mesh.Triangle(a, b, c);
            mesh.Triangle(a, c, d);
        }

        static void AddRoad(MeshBuffer mesh, StreetMapData.Road road)
        {
            float half = road.Width * .5f;
            Vector3 a = road.Point(0f, -half); Vector3 b = road.Point(road.Length, -half);
            Vector3 c = road.Point(road.Length, half); Vector3 d = road.Point(0f, half);
            a.y = b.y = c.y = d.y = road.Drive ? .025f : .04f;
            mesh.Triangle(a, b, c);
            mesh.Triangle(a, c, d);
        }

        static void AddBuilding(MeshBuffer mesh, StreetMapData.Building house)
        {
            Vector2[] p = house.Footprint;
            float top = Mathf.Max(2.5f, house.Height);
            float signedArea = 0f;
            for (int i = 0; i < p.Length; i++)
            {
                Vector2 a = p[i], b = p[(i + 1) % p.Length];
                signedArea += a.x * b.y - b.x * a.y;
            }
            bool counterClockwise = signedArea > 0f;
            for (int i = 0; i < p.Length; i++)
            {
                Vector2 a = p[i], b = p[(i + 1) % p.Length];
                Vector3 a0 = new Vector3(a.x, .02f, a.y);
                Vector3 b0 = new Vector3(b.x, .02f, b.y);
                Vector3 a1 = new Vector3(a.x, top, a.y);
                Vector3 b1 = new Vector3(b.x, top, b.y);
                if (counterClockwise)
                {
                    mesh.Triangle(a0, b1, b0);
                    mesh.Triangle(a0, a1, b1);
                }
                else
                {
                    mesh.Triangle(a0, b0, b1);
                    mesh.Triangle(a0, b1, a1);
                }
            }

            // Roof faces use the same source footprint, with no rectangular substitution.
            AddRoof(mesh, p, top);
        }

        static int GetBuildingStyle(StreetMapData.Building house)
        {
            unchecked
            {
                int hash = 23;
                hash = hash * 31 + Mathf.RoundToInt((house.MinX + house.MaxX) * 1.7f);
                hash = hash * 31 + Mathf.RoundToInt((house.MinZ + house.MaxZ) * 1.9f);
                hash = hash * 31 + Mathf.RoundToInt(house.Height * 3f);
                hash = hash * 31 + house.Footprint.Length;
                return (hash & 0x7fffffff) % 15;
            }
        }

        static void AddWindows(MeshBuffer mesh, StreetMapData.Building house, int style)
        {
            Vector2[] polygon = house.Footprint;
            if (polygon == null || polygon.Length < 3) return;
            float signedArea = 0f;
            for (int i = 0; i < polygon.Length; i++)
            {
                Vector2 a = polygon[i], b = polygon[(i + 1) % polygon.Length];
                signedArea += a.x * b.y - b.x * a.y;
            }
            bool ccw = signedArea > 0f;
            int floors = Mathf.Clamp(Mathf.FloorToInt(house.Height / 3.05f), 1, 18);
            float windowWidth = style % 4 == 0 ? .92f : style % 4 == 1 ? .72f : .82f;
            float windowHeight = style % 3 == 0 ? 1.05f : 1.28f;
            float spacing = style % 3 == 1 ? 2.35f : 2.75f;

            for (int edgeIndex = 0; edgeIndex < polygon.Length; edgeIndex++)
            {
                Vector2 a = polygon[edgeIndex], b = polygon[(edgeIndex + 1) % polygon.Length];
                Vector2 edge = b - a;
                float length = edge.magnitude;
                if (length < 2.2f) continue;
                Vector3 tangent = new Vector3(edge.x, 0f, edge.y).normalized;
                Vector2 outward2 = ccw ? new Vector2(edge.y, -edge.x) : new Vector2(-edge.y, edge.x);
                outward2.Normalize();
                Vector3 outward = new Vector3(outward2.x, 0f, outward2.y);
                int count = Mathf.Clamp(Mathf.FloorToInt(length / spacing), 1, 8);
                for (int floor = 0; floor < floors; floor++)
                {
                    float y = .02f + floor * 3.05f + 1.45f;
                    if (y + windowHeight * .5f > house.Height - .25f) continue;
                    for (int window = 0; window < count; window++)
                    {
                        float t = (window + 1f) / (count + 1f);
                        Vector2 point = Vector2.Lerp(a, b, t);
                        Vector3 centre = new Vector3(point.x, y, point.y) + outward * .035f;
                        AddFacadeQuad(mesh, centre, tangent, windowWidth, windowHeight);
                    }
                }
            }
        }

        static void AddFacadeQuad(MeshBuffer mesh, Vector3 centre, Vector3 tangent, float width, float height)
        {
            Vector3 right = tangent * (width * .5f);
            Vector3 up = Vector3.up * (height * .5f);
            Vector3 a = centre - right - up, b = centre + right - up;
            Vector3 c = centre + right + up, d = centre - right + up;
            mesh.Triangle(a, c, b); mesh.Triangle(a, d, c);
            mesh.Triangle(a, b, c); mesh.Triangle(a, c, d);
        }

        static void AddBalconies(MeshBuffer mesh, StreetMapData.Building house, int style)
        {
            Vector2[] p = house.Footprint;
            if (p == null || p.Length < 3) return;
            int floors = Mathf.Clamp(Mathf.FloorToInt(house.Height / 3.05f), 1, 18);
            if (floors < 2) return;
            Vector2 a = p[0], b = p[1];
            Vector2 edge = b - a;
            if (edge.sqrMagnitude < 4f) return;
            Vector3 tangent = new Vector3(edge.x, 0f, edge.y).normalized;
            Vector3 outward = new Vector3(tangent.z, 0f, -tangent.x);
            if (style % 2 == 0) outward = -outward;
            Vector2 centre2 = (a + b) * .5f;
            float width = Mathf.Min(1.9f, edge.magnitude * .45f);
            int step = style % 4 == 1 ? 2 : 3;
            for (int floor = 1; floor < floors; floor += step)
            {
                Vector3 centre = new Vector3(centre2.x, floor * 3.05f + .58f, centre2.y) + outward * .42f;
                AddOrientedBox(mesh, centre, tangent, outward, width, .82f, .12f);
                Vector3 rail = centre + Vector3.up * .52f + outward * .34f;
                AddOrientedBox(mesh, rail, tangent, outward, width, .08f, .07f);
                AddOrientedBox(mesh, rail - tangent * (width * .48f) - Vector3.up * .25f,
                    tangent, outward, .07f, .50f, .07f);
                AddOrientedBox(mesh, rail + tangent * (width * .48f) - Vector3.up * .25f,
                    tangent, outward, .07f, .50f, .07f);
            }
        }

        static void AddRoofDetails(MeshBuffer mesh, StreetMapData.Building house, int style)
        {
            float top = Mathf.Max(2.5f, house.Height);
            float width = Mathf.Max(1.5f, house.MaxX - house.MinX);
            float depth = Mathf.Max(1.5f, house.MaxZ - house.MinZ);
            Vector3 centre = new Vector3((house.MinX + house.MaxX) * .5f, top, (house.MinZ + house.MaxZ) * .5f);
            if (style % 3 == 0)
            {
                AddOrientedBox(mesh, centre + Vector3.up * .42f, Vector3.right, Vector3.forward,
                    Mathf.Min(2.4f, width * .42f), Mathf.Min(1.8f, depth * .42f), .84f);
            }
            else if (style % 3 == 1)
            {
                float railHeight = .28f;
                AddOrientedBox(mesh, centre + new Vector3(0f, .14f, depth * .5f - .08f),
                    Vector3.right, Vector3.forward, width, .16f, railHeight);
                AddOrientedBox(mesh, centre + new Vector3(0f, .14f, -depth * .5f + .08f),
                    Vector3.right, Vector3.forward, width, .16f, railHeight);
                AddOrientedBox(mesh, centre + new Vector3(width * .5f - .08f, .14f, 0f),
                    Vector3.forward, Vector3.right, depth, .16f, railHeight);
                AddOrientedBox(mesh, centre + new Vector3(-width * .5f + .08f, .14f, 0f),
                    Vector3.forward, Vector3.right, depth, .16f, railHeight);
            }
            else
            {
                AddOrientedBox(mesh, centre + new Vector3(-.48f, .27f, .35f),
                    Vector3.right, Vector3.forward, .72f, .62f, .54f);
                AddOrientedBox(mesh, centre + new Vector3(.48f, .27f, -.35f),
                    Vector3.right, Vector3.forward, .72f, .62f, .54f);
            }
        }

        static void AddOrientedBox(MeshBuffer mesh, Vector3 centre, Vector3 rightAxis,
            Vector3 forwardAxis, float width, float depth, float height)
        {
            Vector3 r = rightAxis.normalized * (width * .5f);
            Vector3 f = forwardAxis.normalized * (depth * .5f);
            Vector3 u = Vector3.up * (height * .5f);
            Vector3 p000 = centre - r - f - u, p100 = centre + r - f - u;
            Vector3 p110 = centre + r + f - u, p010 = centre - r + f - u;
            Vector3 p001 = centre - r - f + u, p101 = centre + r - f + u;
            Vector3 p111 = centre + r + f + u, p011 = centre - r + f + u;
            mesh.Triangle(p000,p110,p100); mesh.Triangle(p000,p010,p110);
            mesh.Triangle(p001,p101,p111); mesh.Triangle(p001,p111,p011);
            mesh.Triangle(p000,p100,p101); mesh.Triangle(p000,p101,p001);
            mesh.Triangle(p100,p110,p111); mesh.Triangle(p100,p111,p101);
            mesh.Triangle(p110,p010,p011); mesh.Triangle(p110,p011,p111);
            mesh.Triangle(p010,p000,p001); mesh.Triangle(p010,p001,p011);
        }

        // Separate helper avoids allocating roof vertices into the building wall loop.
        static void AddRoof(MeshBuffer mesh, Vector2[] polygon, float height)
        {
            List<int> triangles = Triangulate(polygon);
            for (int i = 0; i < triangles.Count; i += 3)
            {
                Vector2 a = polygon[triangles[i]];
                Vector2 b = polygon[triangles[i + 1]];
                Vector2 c = polygon[triangles[i + 2]];
                mesh.Triangle(new Vector3(a.x, height, a.y),
                              new Vector3(c.x, height, c.y),
                              new Vector3(b.x, height, b.y));
            }
        }

        static void AddArea(MeshBuffer mesh, Vector2[] polygon, float height)
        {
            List<int> triangles = Triangulate(polygon);
            for (int i = 0; i < triangles.Count; i += 3)
            {
                Vector2 a = polygon[triangles[i]];
                Vector2 b = polygon[triangles[i + 1]];
                Vector2 c = polygon[triangles[i + 2]];
                mesh.Triangle(new Vector3(a.x, height, a.y),
                              new Vector3(c.x, height, c.y),
                              new Vector3(b.x, height, b.y));
            }
        }

        static List<int> Triangulate(Vector2[] polygon)
        {
            var result = new List<int>();
            if (polygon == null || polygon.Length < 3) return result;
            var remaining = new List<int>(polygon.Length);
            float area = 0f;
            for (int i = 0; i < polygon.Length; i++)
            {
                Vector2 a = polygon[i], b = polygon[(i + 1) % polygon.Length];
                area += a.x * b.y - b.x * a.y;
                Vector2 previous = polygon[(i + polygon.Length - 1) % polygon.Length];
                Vector2 current = polygon[i];
                Vector2 next = polygon[(i + 1) % polygon.Length];
                Vector2 incoming = current - previous;
                Vector2 outgoing = next - current;
                if (incoming.sqrMagnitude < 1e-10f) continue;
                // OSM rings often contain redundant points along straight walls.
                // Drop only forward-collinear points; keep genuine corners.
                if (Mathf.Abs(Cross(incoming, outgoing)) <= 1e-6f &&
                    Vector2.Dot(incoming, outgoing) > 0f) continue;
                remaining.Add(i);
            }
            if (remaining.Count < 3)
                throw new FormatException("OSM polygon collapsed after removing duplicate/collinear points.");
            if (area < 0f) remaining.Reverse();

            int expectedTriangleCount = remaining.Count - 2;
            int guard = remaining.Count * remaining.Count;
            while (remaining.Count > 3 && guard-- > 0)
            {
                bool clipped = false;
                for (int i = 0; i < remaining.Count; i++)
                {
                    int ia = remaining[(i + remaining.Count - 1) % remaining.Count];
                    int ib = remaining[i];
                    int ic = remaining[(i + 1) % remaining.Count];
                    Vector2 a = polygon[ia], b = polygon[ib], c = polygon[ic];
                    if (Cross(b - a, c - b) <= 1e-6f) continue;
                    bool contains = false;
                    for (int j = 0; j < remaining.Count; j++)
                    {
                        int candidate = remaining[j];
                        if (candidate == ia || candidate == ib || candidate == ic) continue;
                        if (InsideTriangle(polygon[candidate], a, b, c)) { contains = true; break; }
                    }
                    if (contains) continue;
                    result.Add(ia); result.Add(ib); result.Add(ic);
                    remaining.RemoveAt(i);
                    clipped = true;
                    break;
                }
                if (!clipped) break;
            }
            if (remaining.Count == 3)
            {
                result.Add(remaining[0]); result.Add(remaining[1]); result.Add(remaining[2]);
            }
            if (result.Count != expectedTriangleCount * 3)
                throw new FormatException("Could not triangulate an OSM polygon; refusing to create a broken roof/water surface.");
            return result;
        }

        static float Cross(Vector2 a, Vector2 b) => a.x * b.y - a.y * b.x;

        static bool InsideTriangle(Vector2 p, Vector2 a, Vector2 b, Vector2 c)
        {
            float c1 = Cross(b - a, p - a);
            float c2 = Cross(c - b, p - b);
            float c3 = Cross(a - c, p - c);
            return c1 >= -1e-6f && c2 >= -1e-6f && c3 >= -1e-6f;
        }

        GameObject CreateTileObjects(Vector2Int coordinate, Tile tile)
        {
            var root = new GameObject($"Arzamas_Tile_{coordinate.x}_{coordinate.y}");
            root.transform.SetParent(transform, false);
            root.transform.position = Vector3.zero;
            AddMesh(root.transform, "Ground", tile.Ground, ref tile.GroundMesh, grass, true);
            AddMesh(root.transform, "Roads", tile.Roads, ref tile.RoadMesh, asphalt, true);
            AddMesh(root.transform, "Sidewalks", tile.Sidewalks, ref tile.SidewalkMesh, pavement, true);
            for (int style = 0; style < tile.BuildingStyles.Length; style++)
                AddMesh(root.transform, "Buildings_Style_" + style, tile.BuildingStyles[style],
                    ref tile.BuildingStyleMeshes[style], facadeMaterials[style], true);
            AddMesh(root.transform, "Building_Windows", tile.Windows, ref tile.WindowsMesh, windowMaterial, false);
            AddMesh(root.transform, "Building_Balconies", tile.Balconies, ref tile.BalconiesMesh, balconyMaterial, false);
            AddMesh(root.transform, "Green", tile.Green, ref tile.GreenMesh, grass, false);
            AddMesh(root.transform, "Water", tile.Water, ref tile.WaterMesh, water, false);
            return root;
        }

        void AddMesh(Transform parent, string objectName, MeshBuffer buffer, ref Mesh mesh,
                     Material material, bool collider)
        {
            if (buffer.Vertices.Count == 0) return;
            if (mesh == null)
            {
                mesh = buffer.Build(objectName);
                ownedMeshes.Add(mesh);
            }
            var child = new GameObject(objectName);
            child.transform.SetParent(parent, false);
            var filter = child.AddComponent<MeshFilter>();
            filter.sharedMesh = mesh;
            child.AddComponent<MeshRenderer>().sharedMaterial = material;
            if (collider)
                child.AddComponent<MeshCollider>().sharedMesh = mesh;
        }
    }
}

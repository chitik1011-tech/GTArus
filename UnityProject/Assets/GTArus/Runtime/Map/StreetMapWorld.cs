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
            public readonly MeshBuffer Buildings = new MeshBuffer();
            public readonly MeshBuffer Green = new MeshBuffer();
            public readonly MeshBuffer Water = new MeshBuffer();
            public Mesh GroundMesh, RoadMesh, SidewalkMesh, BuildingMesh, GreenMesh, WaterMesh;
        }

        readonly Dictionary<Vector2Int, Tile> tiles = new Dictionary<Vector2Int, Tile>();
        readonly Dictionary<Vector2Int, GameObject> liveTiles = new Dictionary<Vector2Int, GameObject>();
        readonly List<Mesh> ownedMeshes = new List<Mesh>();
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
        }

        void ValidateMaterials()
        {
            if (asphalt == null || pavement == null || building == null || grass == null || water == null)
                throw new InvalidOperationException("Assign all five GTArus URP city materials before loading the map.");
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
                AddBuilding(GetTile(x, z).Buildings, house);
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
            AddMesh(root.transform, "Ground", tile.Ground, ref tile.GroundMesh, grass, false);
            AddMesh(root.transform, "Roads", tile.Roads, ref tile.RoadMesh, asphalt, false);
            AddMesh(root.transform, "Sidewalks", tile.Sidewalks, ref tile.SidewalkMesh, pavement, false);
            AddMesh(root.transform, "Buildings", tile.Buildings, ref tile.BuildingMesh, building, true);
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

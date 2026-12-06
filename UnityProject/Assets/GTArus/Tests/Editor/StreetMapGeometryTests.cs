using System.Collections.Generic;
using System.Reflection;
using NUnit.Framework;
using UnityEngine;

namespace GTArus.Map.Tests
{
    public sealed class StreetMapGeometryTests
    {
        static List<int> Triangulate(Vector2[] polygon)
        {
            MethodInfo method = typeof(StreetMapWorld).GetMethod(
                "Triangulate", BindingFlags.NonPublic | BindingFlags.Static);
            Assert.IsNotNull(method);
            return (List<int>)method.Invoke(null, new object[] { polygon });
        }

        static float TriangleArea(Vector2 a, Vector2 b, Vector2 c)
            => Mathf.Abs((b.x - a.x) * (c.y - a.y) -
                         (b.y - a.y) * (c.x - a.x)) * .5f;

        [Test]
        public void ConcaveBuildingFootprintTriangulatesWithoutFillingTheNotch()
        {
            Vector2[] polygon =
            {
                new Vector2(0, 0), new Vector2(4, 0), new Vector2(4, 1),
                new Vector2(1, 1), new Vector2(1, 4), new Vector2(0, 4)
            };
            List<int> triangles = Triangulate(polygon);
            Assert.AreEqual(12, triangles.Count);

            float total = 0f;
            for (int i = 0; i < triangles.Count; i += 3)
                total += TriangleArea(polygon[triangles[i]], polygon[triangles[i + 1]],
                                      polygon[triangles[i + 2]]);
            Assert.AreEqual(7f, total, .0001f);
        }

        [Test]
        public void CollinearOsmVerticesAreRemovedBeforeTriangulation()
        {
            Vector2[] polygon =
            {
                new Vector2(0, 0), new Vector2(1, 0), new Vector2(2, 0),
                new Vector2(2, 2), new Vector2(0, 2)
            };
            List<int> triangles = Triangulate(polygon);
            Assert.AreEqual(6, triangles.Count);

            float total = 0f;
            for (int i = 0; i < triangles.Count; i += 3)
                total += TriangleArea(polygon[triangles[i]], polygon[triangles[i + 1]],
                                      polygon[triangles[i + 2]]);
            Assert.AreEqual(4f, total, .0001f);
        }
    }
}

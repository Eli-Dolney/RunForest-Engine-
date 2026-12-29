#if UNITY_EDITOR
using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEngine;

/// Tools > LTW Forest > Make terrain: turns a saved forest into a normal Unity Terrain with its hills and trees.
/// Unity's own terrain draws the trees, so start thin (0.02) and go up from there.
public class LtwForestToTerrain : EditorWindow
{
    string forest = "", world = "";
    float density = 0.02f;

    [MenuItem("Tools/LTW Forest/Make terrain")]
    static void Open() { GetWindow<LtwForestToTerrain>("LTW Forest"); }

    void OnGUI()
    {
        forest = EditorGUILayout.TextField("Forest folder (forest.json)", forest);
        world = EditorGUILayout.TextField("World folder (height.r32)", world);
        density = EditorGUILayout.Slider("Trees", density, 0f, 1f);
        GUILayout.Label("Import the tree models first; they are found by name.");
        if (GUILayout.Button("Make terrain")) Make();
    }

    void Make()
    {
        var file = new LtwForestFile(forest);
        byte[] raw = File.ReadAllBytes(Path.Combine(world, "height.r32"));
        int n = Mathf.RoundToInt(Mathf.Sqrt(raw.Length / 4));
        var h = new float[n * n];
        System.Buffer.BlockCopy(raw, 0, h, 0, raw.Length);
        float low = float.MaxValue, high = float.MinValue;
        foreach (float v in h) { low = Mathf.Min(low, v); high = Mathf.Max(high, v); }
        const int R = 2049;
        var map = new float[R, R];
        for (int j = 0; j < R; j++)
            for (int i = 0; i < R; i++)
            {
                float u = Mathf.Clamp(i / (R - 1f) * n - 0.5f, 0, n - 1.001f), w = Mathf.Clamp((1 - j / (R - 1f)) * n - 0.5f, 0, n - 1.001f);
                int a = (int)u, b = (int)w, k = b * n + a;
                float y = Mathf.Lerp(Mathf.Lerp(h[k], h[k + 1], u - a), Mathf.Lerp(h[k + n], h[k + n + 1], u - a), w - b);
                map[j, i] = (y - low) / (high - low);
            }
        var data = new TerrainData { heightmapResolution = R };
        float size = file.info.world_size;
        data.size = new Vector3(size, high - low, size);
        data.SetHeights(0, 0, map);

        var kinds = new List<TreePrototype>();
        var place = new Dictionary<int, int>();
        for (int t = 0; t < file.info.trees.Length; t++)
        {
            string name = Path.GetFileNameWithoutExtension(file.info.trees[t]);
            foreach (string id in AssetDatabase.FindAssets(name + " t:GameObject"))
            {
                string path = AssetDatabase.GUIDToAssetPath(id);
                if (Path.GetFileNameWithoutExtension(path) != name) continue;
                place[t] = kinds.Count;
                kinds.Add(new TreePrototype { prefab = AssetDatabase.LoadAssetAtPath<GameObject>(path) });
                break;
            }
            if (!place.ContainsKey(t)) Debug.LogWarning("Model not found: " + name);
        }
        data.treePrototypes = kinds.ToArray();
        var trees = new List<TreeInstance>();
        for (int t = 0; t < file.info.count.Length; t++)
            file.Read(t, density, tree =>
            {
                int k;
                if (!place.TryGetValue(tree.kind, out k)) return;
                trees.Add(new TreeInstance
                {
                    position = new Vector3(tree.position.x / size + 0.5f, 0, tree.position.z / size + 0.5f),
                    prototypeIndex = k, widthScale = tree.size, heightScale = tree.size, rotation = tree.turn * Mathf.Deg2Rad,
                    color = Color.white, lightmapColor = Color.white
                });
            });
        data.SetTreeInstances(trees.ToArray(), true);
        AssetDatabase.CreateAsset(data, AssetDatabase.GenerateUniqueAssetPath("Assets/LtwForest.asset"));
        var go = Terrain.CreateTerrainGameObject(data);
        go.transform.position = new Vector3(-size / 2, low, -size / 2);
        Debug.Log(trees.Count + " trees on the terrain");
    }
}
#endif

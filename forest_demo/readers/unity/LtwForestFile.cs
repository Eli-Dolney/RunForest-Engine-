using System;
using System.IO;
using UnityEngine;

/// Reads a forest saved by the LTW forest system (forest.json + trees.bin). The format is described in FORMAT.md.
[Serializable]
public class LtwForestInfo
{
    public string format; public int version; public int total;
    public float world_size, tile_size; public int tiles_per_side;
    public float y_min, y_step, size_min, size_step, most_trees_per_hectare;
    public string[] trees; public int[] first; public int[] count;
}

public struct LtwTree
{
    public Vector3 position;   // Unity axes, metres, middle of the world at 0,0
    public float turn;         // degrees around the up axis
    public float size;
    public int kind;           // number in LtwForestInfo.trees
}

public class LtwForestFile
{
    public readonly LtwForestInfo info;
    readonly byte[] data;

    public LtwForestFile(string folder)
    {
        info = JsonUtility.FromJson<LtwForestInfo>(File.ReadAllText(Path.Combine(folder, "forest.json")));
        data = File.ReadAllBytes(Path.Combine(folder, "trees.bin"));
        if (info.format != "ltw-forest" || info.version != 1 || data.Length != (long)info.total * 12)
            throw new InvalidDataException("Not a forest of version 1: " + folder);
    }

    int U16(int at) { return data[at] | data[at + 1] << 8; }

    /// Calls take() for every tree of a tile that stands at this density (0..1). Returns how many there were.
    public int Read(int tile, float density, Action<LtwTree> take)
    {
        int limit = Mathf.RoundToInt(Mathf.Clamp01(density) * 65535f), n = 0;
        float ox = tile % info.tiles_per_side * info.tile_size - info.world_size / 2, oz = tile / info.tiles_per_side * info.tile_size - info.world_size / 2;
        for (int i = 0; i < info.count[tile]; i++)
        {
            int a = (info.first[tile] + i) * 12;
            if (U16(a + 10) > limit) break; // the trees of a tile are sorted
            LtwTree t;
            float x = ox + U16(a) / 65535f * info.tile_size, z = oz + U16(a + 2) / 65535f * info.tile_size;
            t.position = new Vector3(x, info.y_min + U16(a + 4) * info.y_step, -z); // Unity's z points the other way
            t.kind = data[a + 6];
            t.turn = -data[a + 7] / 256f * 360f;
            t.size = info.size_min + data[a + 8] * info.size_step;
            take(t);
            n++;
        }
        return n;
    }
}

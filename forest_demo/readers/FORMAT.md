# The forest files (version 1)

A saved forest is a folder with two files. Any engine can read them.

**forest.json**: `total` (trees), `world_size` and `tile_size` in metres, `tiles_per_side`, `y_min`, `y_step`, `size_min`, `size_step`, `trees` (the models), and for every tile `first` (number of its first tree), `count`, `low`, `high` (lowest and highest foot of a tree) and `steps` (16 numbers: how many trees have an order of at most ((i + 1) / 16)^2). Tiles go row by row from the north-west corner. The middle of the world is 0, 0.

**trees.bin**: 12 bytes for every tree, lowest byte first.

| Bytes | What | How to use it |
|---|---|---|
| 0-1 | x | tile corner + x / 65535 * tile_size (east) |
| 2-3 | z | tile corner + z / 65535 * tile_size (south) |
| 4-5 | y | y_min + y * y_step (up) |
| 6 | kind | number in `trees` |
| 7 | turn | / 256 * 360 degrees around the up axis |
| 8 | size | size_min + size * size_step |
| 9 | random | free, for example for colour |
| 10-11 | order | the tree stands when density * 65535 >= order |

The trees of a tile are sorted by `order`. For a thinner forest read only the first part of every tile: trees are added or taken away, none of them move, and the big ones come first.

Axes: Godot is x east, y up, z south. Unity: (x, y, -z). Unreal, in centimetres: (x, z, y) * 100.

The world folder has `height.r32` (2048 x 2048 floats in metres, north row first, the middle of a pixel is the place) and `density.png` (white = full forest).

- `check_forest.py`: example in Python; also counts again what the graphics card says it sees.
- `unity/`: reader, and a tool that makes a Unity Terrain. It has never run in Unity.
- `unreal/`: script that places the trees as foliage. It has never run in Unreal.

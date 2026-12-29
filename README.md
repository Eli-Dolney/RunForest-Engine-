# RunForest Engine

**Ten million trees in Godot 4.8, with one slider from an empty meadow to deep forest.**

An open system for very large forests, inside the normal, free Godot. The graphics card chooses every frame which trees to draw and how. The test world is 4 x 4 km with 10,264,714 trees and comes in five versions: green valley, northern summer, autumn, winter and redwoods. It is an experiment that keeps growing.

[![Short preview of the forest](docs/preview.webp)](https://github.com/Eli-Dolney/RunForest-Engine-/raw/video/runforest_1080p60.mp4)

**[Watch the full video](https://github.com/Eli-Dolney/RunForest-Engine-/raw/video/runforest_1080p60.mp4)** (50 seconds, 1080p, 60 frames a second, 89 MB). It was filmed on an RTX 4080 frame by frame, with the settings of the game but four times as many pixels for smoother edges, so it is not a live recording. Live speeds are below. The pictures below (except the redwoods) are newer than the film: calmer birch trunks and crisper treetops.

| | |
|---|---|
| ![Grassy hill above a forested valley](docs/hill.jpg) | ![Inside the wood](docs/wood.jpg) |
| ![Over the treetops](docs/valley.jpg) | ![All ten million trees](docs/all.jpg) |
| ![Autumn](docs/autumn.jpg) | ![Winter](docs/winter.jpg) |
| ![Northern summer](docs/northwoods.jpg) | ![Redwoods](docs/redwoods.jpg) |

## Results
Measured on an RTX 4080 with an i7-14700K, in a 2560 x 1440 window with 4x edge smoothing, green valley. Frames a second, with the slowest 1% in brackets:

| Place | 111,463 trees | 830,670 trees | 2.57 million trees | 10.26 million trees |
|---|---|---|---|---|
| High above the forest | 391 (336) | 253 (210) | 220 (181) | 208 (176) |
| On a ridge | 327 (285) | 223 (184) | 208 (168) | 193 (153) |
| At the lake | 191 (164) | 153 (131) | 175 (153) | 152 (126) |
| On the grassy hill | 181 (153) | 148 (124) | 147 (123) | 138 (118) |
| In a meadow | 180 (152) | 150 (135) | 133 (119) | 117 (101) |
| Inside the thick wood | 130 (112) | 109 (95) | 121 (102) | 106 (93) |

The numbers are the trees standing in the world. Most graphics memory seen was 5 GB, counting everything open on the computer. Press **B** to measure your own; other cards are not tested yet, so your `forest_speed.txt` is very welcome as an issue.

## Try it
1. Download or clone this project (about 400 MB). Start [Godot 4.8](https://godotengine.org/), choose Import and pick `project.godot`. The first time it reads all models, which takes a few minutes.
2. Press F5. The first start of every forest grows its trees (some seconds) and saves them.
3. W A S D walk, Shift fast, F fly. Tab frees the mouse for the sliders. **Trees** goes from none to all of them.
4. Keys **1 to 5** jump to the best views, **M** makes edges smoother (2x, 4x, 8x), **H** hides the panel.
5. Press **B** for the speed test, about a minute. It writes `forest_speed.txt` into this folder.

Slow? Lower "Detail near by", then "All trees up to".

## How it works
- **Near:** the real models with three detail levels. **Far:** one card per tree with a picture taken from the side you look at (8 sides, 4 heights).
- **The graphics card chooses** every frame which trees to draw and how. The processor only tells it where the camera is.
- **One slider:** every tree has a number that says at which density it appears. More density only adds trees; none move.
- **Far away fewer trees are drawn,** the biggest ones, a little wider. The ground takes the colour of the treetops.
- **Shadows:** a tree drawn as a model throws the shadow of a lighter model, from 60 m on of a much lighter one; further away the pictures, turned to the sun, throw them. Beyond 380 m there are none.
- **Grass** is made of real blades, up to 400 for each square metre near by and fewer, wider ones further away, out to 400 m. It follows every slope and moves in the wind. Colour, length and flowers: `grass` in `mixes.json`.
- **Small plants** are invented around the camera, always the same at the same place.
- **Light:** every forest has its own sky picture, and the sun stands where it stands in that picture. In the middle of the "Time of day" slider you see exactly that light. Under the trees less light arrives from the sky, and trunks inside the forest lie in its shade.

## Your own forest
- `forest_demo/mixes.json`: which trees and plants, how often, how big. The forest grows again by itself when this changes.
- `forest_demo/world/`: height map and density map. Paint the density map to make clearings and roads.
- New or changed trees need new far-away pictures: `godot --path . -s res://forest_demo/bake_all.gd -- Northwoods` (or another mix).
- In your own game: copy `addons/ltw_forest`, add a `Forest` node with `forest.gd`, and fill it like `plant()` in `forest_demo/demo.gd` does.
- `forest_demo/readers/`: the file format, and readers for Unity, Unreal and Python.
- `forest_demo/profile.gd` measures what each part costs, `movie.gd` films the forest.

## Limits
- Forward+ only. Tested with Vulkan on Windows with an RTX 4080, and on Linux without a graphics card. Not tested on AMD, Intel or Mac, nor with Direct3D 12. TAA is not tested, leave it off.
- The forest shows when the game runs, not in the editor.
- Slowest is standing inside a thick wood: near trees and their shadows cost the most there. On open hills it is the grass.
- The Unity and Unreal readers only place trees; those engines then draw them their own way. Neither has run in the real program.
- Animals, rivers, seasons that change and trees that fall are not in it.

## License and credit
Code and our 69 tree and plant models: MIT, see [`LICENSE`](LICENSE). Use them in free or paid projects.
Beyond the license text, no credit is needed. If you make something with it, a mention or a tag of [@Eli-Dolney](https://github.com/Eli-Dolney) would make our day, because we'd love to see it.

The textures and skies are made from CC0 photo scans by [Poly Haven](https://polyhaven.com) and [ambientCG](https://ambientcg.com), listed in [`CREDITS.md`](CREDITS.md). Thank you!
The idea was inspired by the Chlorophyll Engine; nothing here comes from its code or files.

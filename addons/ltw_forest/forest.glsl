#[versions]
tiles = "#define PASS_TILES";
cap = "#define PASS_CAP";
trees = "#define PASS_TREES";
plants = "#define PASS_PLANTS";
args = "#define PASS_ARGS";
write = "#define PASS_WRITE";

#[compute]
#version 450
#VERSION_DEFINES
// Every frame the graphics card itself decides what to draw:
//   tiles  : which tiles of 64 m can be seen, and how many trees of each are worth looking at
//   cap    : how much work that is for the next step, never more than a graphics card allows in one go
//   trees  : for every tree in them: seen or not, how detailed, or a far-away picture
//   plants : invents the small plants around the camera, always the same ones at the same place
//   args   : how much work the last step has
//   write  : hands the chosen trees to Godot's MultiMeshes
#ifdef PASS_WRITE
layout(local_size_x = 64) in;
#elif defined(PASS_PLANTS)
layout(local_size_x = 8, local_size_y = 8) in;
#elif defined(PASS_ARGS) || defined(PASS_CAP)
layout(local_size_x = 1) in;
#else
layout(local_size_x = 64) in;
#endif

struct Tile { uint first; uint count; float low; float high; uint upto[16]; };
struct Seen { vec4 at; vec4 info; }; // place + size, turn + kind + fade + random

layout(set = 0, binding = 0, std430) restrict readonly buffer Params {
	vec4 plane[6];
	vec4 cam;       // place, angle factor: height / distance is what the detail levels are chosen by
	vec4 world;     // size, tile size, tiles per side, number of tiles
	vec4 dens;      // slider 0..1, thinning distance, thinning power, least share kept
	vec4 lod;       // smallest height / distance for level 0, 1, 2; width of the blend into pictures
	vec4 shadow;    // distance of model shadows, of picture shadows, y_min, y_step
	vec4 plant;     // cell size, distance, amount, kinds of plants
	vec4 more;      // kinds of trees, hide behind hills 0/1, height px, density px
	vec4 sun;       // direction towards the sun, up to where shadows of fine models are drawn
} P;
layout(set = 0, binding = 1, std430) restrict readonly buffer Tiles { Tile tile[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer Trees { uint tree[]; };
layout(set = 0, binding = 3, std430) restrict buffer Chunks { uvec2 chunk[]; };
layout(set = 0, binding = 4, std430) restrict buffer Work { uint wx; uint wy; uint wz; uint wpad; } work;
layout(set = 0, binding = 5, std430) restrict readonly buffer Kinds { vec4 kind[]; }; // trees: height, reach; plants: height, reach, chance under trees, chance in clearings, then smallest, largest size
layout(set = 0, binding = 6, std430) restrict buffer Counts { uint count[]; };
layout(set = 0, binding = 7, std430) restrict buffer SeenList { Seen seen[]; };
layout(set = 0, binding = 8, std430) restrict readonly buffer Bins { uvec2 bin[]; }; // start in the list, room
layout(set = 0, binding = 9, std430) restrict buffer Args { uint arg[]; };
layout(set = 0, binding = 10) uniform sampler2D heights;
layout(set = 0, binding = 11) uniform sampler2D density;

const uint MAX_CHUNKS = 131072u;
const float BIG = 0.055;

float height_at(vec2 xz) {
	vec2 u = clamp((xz / P.world.x + 0.5) * P.more.z - 0.5, vec2(0.0), vec2(P.more.z - 1.001));
	ivec2 i = ivec2(u);
	u -= vec2(i);
	float a = texelFetch(heights, i, 0).r, b = texelFetch(heights, i + ivec2(1, 0), 0).r;
	float c = texelFetch(heights, i + ivec2(0, 1), 0).r, d = texelFetch(heights, i + ivec2(1, 1), 0).r;
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}
// how much of the forest is kept at a distance: near = all of it, far = the biggest trees only
float keep(float d) {
	return min(P.dens.x, max(P.dens.w, pow(P.dens.y / max(d, 1.0), P.dens.z)));
}
bool in_view(vec3 p, float r) {
	for (int i = 0; i < 6; i++) if (dot(P.plane[i].xyz, p) - P.plane[i].w > r) return false;
	return true;
}
void add(uint b, Seen s) {
	uint n = atomicAdd(count[b], 1u);
	if (n < bin[b].y) seen[bin[b].x + n] = s;
}
uint hash(uint x) { x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16; return x; }

#ifdef PASS_TILES
void main() {
	uint t = gl_GlobalInvocationID.x;
	if (t >= uint(P.world.w)) return;
	Tile q = tile[t];
	if (q.count == 0u) return;
	uint side = uint(P.world.z);
	vec3 lo = vec3(float(t % side) * P.world.y - P.world.x * 0.5, q.low, float(t / side) * P.world.y - P.world.x * 0.5);
	vec3 hi = vec3(lo.x + P.world.y, q.high + 40.0, lo.z + P.world.y);
	vec3 mid = (lo + hi) * 0.5, ext = (hi - lo) * 0.5 + 12.0;
	vec3 gap = max(abs(P.cam.xyz - mid) - ext, vec3(0.0));
	float d = length(gap);
	bool near = d < 30.0;
	// trees just outside the picture can still throw a shadow into it
	float extra = d < P.shadow.y ? 45.0 : 0.0;
	if (!near) {
		for (int i = 0; i < 6; i++) {
			vec4 p = P.plane[i];
			if (dot(p.xyz, mid) - p.w > dot(abs(p.xyz), ext) + extra) return;
		}
		if (P.more.y > 0.5 && d > 150.0) { // behind a hill?
			bool hidden = true; // only when a hill is in front of the treetops at the middle and at all four corners
			for (int c = 0; c < 5 && hidden; c++) {
				vec3 top = vec3(c == 0 ? mid.x : ((c & 1) == 0 ? lo.x : hi.x), hi.y, c == 0 ? mid.z : (c < 3 ? lo.z : hi.z));
				vec3 v = top - P.cam.xyz;
				float stop = 1.0 - 50.0 / max(length(v.xz), 51.0);
				bool blocked = false;
				for (int i = 1; i <= 32; i++) {
					vec3 p = P.cam.xyz + v * (stop * float(i) / 32.0);
					if (height_at(p.xz) > p.y + 3.0) { blocked = true; break; }
				}
				hidden = blocked;
			}
			if (hidden) return;
		}
	}
	float k = keep(d);
	uint n = q.upto[clamp(int(ceil(sqrt(k) * 16.0)) - 1, 0, 15)];
	if (n == 0u) return;
	uint c = (n + 63u) / 64u;
	uint at = atomicAdd(work.wx, c);
	for (uint i = 0u; i < c && at + i < MAX_CHUNKS; i++) chunk[at + i] = uvec2(t, i * 64u | (min(64u, n - i * 64u) << 16));
}
#endif

#ifdef PASS_CAP
void main() {
	work.wpad = min(work.wx, MAX_CHUNKS);
	work.wx = (work.wpad + 255u) / 256u;
	work.wy = 256u;
	work.wz = 1u;
}
#endif

#ifdef PASS_TREES
void main() {
	uint job = gl_WorkGroupID.x * 256u + gl_WorkGroupID.y;
	if (job >= min(work.wpad, MAX_CHUNKS)) return;
	uvec2 c = chunk[job];
	uint i = gl_LocalInvocationID.x;
	if (i >= (c.y >> 16)) return;
	uint side = uint(P.world.z), a = (tile[c.x].first + (c.y & 65535u) + i) * 3u;
	uint w0 = tree[a], w1 = tree[a + 1u], w2 = tree[a + 2u];
	vec2 tz = vec2(float(c.x % side), float(c.x / side)) * P.world.y - P.world.x * 0.5;
	vec3 p = vec3(tz.x + float(w0 & 65535u) / 65535.0 * P.world.y, P.shadow.z + float(w1 & 65535u) * P.shadow.w, tz.y + float(w0 >> 16) / 65535.0 * P.world.y);
	uint k = (w1 >> 16) & 255u;
	float turn = float(w1 >> 24) / 256.0 * 6.2831853, size = 0.2 + float(w2 & 255u) * 0.005, rnd = float((w2 >> 8) & 255u) / 255.0;
	float order = float(w2 >> 16) / 65535.0;
	float d = distance(p, P.cam.xyz);
	float have = keep(d);
	if (order > have) return;
	// the last trees before the limit are small and grow, so nothing jumps in or out; at full density all are full size
	float grow = have > 0.995 ? 1.0 : smoothstep(0.0, 0.12, (have - order) / have);
	float whole = min(P.dens.x, BIG);
	float wide = have < whole ? min(sqrt(whole / have), 1.7) : 1.0; // far away fewer trees stand for all of them
	size *= mix(0.35, 1.0, grow);
	float h = kind[k].x * size, r = kind[k].y * size * wide;
	vec3 mid = p + vec3(0.0, h * 0.5, 0.0);
	float ball = length(vec2(h * 0.5, r));
	float s = (min(h, 20.0) + max(h - 20.0, 0.0) * 0.4) * P.cam.w / max(d, 0.5); // giants count for less, or a redwood forest would be all full models
	bool seen_now = in_view(mid, ball);
	Seen o;
	o.at = vec4(p, size);
	uint T = uint(P.more.x);
	if (seen_now) {
		if (s > P.lod.z) {
			uint l = s > P.lod.x ? 0u : (s > P.lod.y ? 1u : 2u);
			o.info = vec4(turn, float(k), 1.0, rnd);
			add(k * 5u + l, o);
		}
		float f = 1.0 - smoothstep(P.lod.z, P.lod.z * P.lod.w, s);
		if (f > 0.0) {
			o.info = vec4(turn, float(k), f + floor(wide * 100.0), rnd);
			add(T * 5u, o);
		}
	}
	// every tree that is drawn as a model also throws the shadow of a model, or it would look lit on one side of a line
	if (d < P.shadow.x && s > P.lod.z * 0.9 && (d < 30.0 || in_view(mid, ball + h * 1.6))) {
		o.info = vec4(turn, float(k), 1.0, rnd);
		add(k * 5u + (d < P.sun.w ? 3u : 4u), o); // further away the shadow of a much lighter model is enough
	} else if (d < P.shadow.y && s > 0.03 && in_view(mid, ball + h * 1.6)) {
		o.info = vec4(turn, float(k), 1.0 + floor(wide * 100.0), rnd);
		add(T * 5u + 1u, o);
	}
}
#endif

#ifdef PASS_PLANTS
void main() {
	uint N = uint(P.plant.w), T = uint(P.more.x);
	float cell = P.plant.x, far = P.plant.y;
	ivec2 g = ivec2(floor(P.cam.xz / cell)) + ivec2(gl_GlobalInvocationID.xy) - ivec2(gl_NumWorkGroups.xy * 4u);
	uint h = hash(uint(g.x) * 73856093u ^ hash(uint(g.y) * 19349663u));
	vec2 j = vec2(h & 65535u, h >> 16) / 65536.0;
	vec2 xz = (vec2(g) + j) * cell;
	if (any(greaterThan(abs(xz), vec2(P.world.x * 0.5 - 4.0)))) return;
	float d2 = length(xz - P.cam.xz);
	if (d2 > far) return;
	float y = height_at(xz);
	if (y < 0.25) return;
	float cover = textureLod(density, xz / P.world.x + 0.5, 0.0).r;
	cover = smoothstep(0.15, 0.6, cover) * smoothstep(0.0, 0.03, P.dens.x); // a thin forest has the plants of a clearing
	h = hash(h);
	// plants of one kind grow together: a slow wave per kind
	float pick = float(h & 65535u) / 65536.0, sum = 0.0, full = cell * cell * P.plant.z;
	for (uint k = 0u; k < N; k++) {
		vec4 a = kind[T + k * 2u], b = kind[T + k * 2u + 1u];
		float f = float(k) * 1.7, wave = 0.5 + 0.5 * sin(xz.x * 0.11 + f * 5.0 + 2.0 * sin(xz.y * 0.07 + f)) * sin(xz.y * 0.13 + f * 3.0 + 2.0 * sin(xz.x * 0.05 - f));
		sum += mix(a.w, a.z, cover) * full * (0.35 + 1.3 * wave);
		if (pick < sum) {
			float size = mix(b.x, b.y, float(h >> 16) / 65536.0) * (1.0 - smoothstep(far * 0.75, far, d2));
			Seen o;
			o.at = vec4(xz.x, y - 0.03, xz.y, size);
			o.info = vec4(float(hash(h) & 65535u) / 65536.0 * 6.2831853, float(k), 1.0, j.x);
			if (size > 0.05 && in_view(o.at.xyz + vec3(0.0, a.x * size * 0.5, 0.0), length(a.xy) * size)) {
				float d = distance(o.at.xyz, P.cam.xyz);
				add(T * 5u + 2u + k * 3u + (d < 3.0 + 14.0 * a.x ? 0u : d < 9.0 + 35.0 * a.x ? 1u : 2u), o);
			}
			return;
		}
	}
}
#endif

#ifdef PASS_ARGS
void main() {
	uint n = uint(P.more.x) * 5u + 2u + uint(P.plant.w) * 3u;
	for (uint i = 0u; i < n; i++) {
		uint c = min(count[i], bin[i].y);
		arg[i * 3u] = clamp((c + 63u) / 64u, 1u, 65535u);
		arg[i * 3u + 1u] = 1u;
		arg[i * 3u + 2u] = 1u;
	}
}
#endif

#ifdef PASS_WRITE
layout(set = 1, binding = 0, std430) restrict writeonly buffer Out { vec4 o[]; };
layout(set = 1, binding = 1, std430) restrict buffer Command { uint cmd[]; };
layout(push_constant, std430) uniform Push { uint b; uint surfaces; uint flat_card; uint pad; };
void main() {
	uint n = min(count[b], bin[b].y), i = gl_GlobalInvocationID.x;
	if (i == 0u) for (uint s = 0u; s < surfaces; s++) cmd[s * 5u + 1u] = n;
	if (i >= n) return;
	Seen s = seen[bin[b].x + i];
	float c = cos(s.info.x) * s.at.w, k = sin(s.info.x) * s.at.w;
	if (flat_card == 1u) { c = s.at.w; k = 0.0; }
	o[i * 4u] = vec4(c, 0.0, k, s.at.x);
	o[i * 4u + 1u] = vec4(0.0, s.at.w, 0.0, s.at.y);
	o[i * 4u + 2u] = vec4(-k, 0.0, c, s.at.z);
	o[i * 4u + 3u] = s.info;
}
#endif

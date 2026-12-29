// Real blades of grass and small flowers. Every blade finds its own place on the ground, its length, its lean and its colour.
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, diffuse_burley;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform sampler2D density : filter_linear, repeat_disable;
uniform float world_size = 4096.0;
uniform float px = 2048.0;
uniform float reach = 400.0;
uniform float near = 9.0;
uniform float amount = 1.0;
uniform float slider = 0.1;
uniform float tall = 0.62;
uniform float under_trees = 0.12;
uniform float flowers = 1.0;
uniform vec3 root_color : source_color = vec3(0.10, 0.16, 0.04);
uniform vec3 tip_color : source_color = vec3(0.50, 0.60, 0.22);
uniform vec3 dry_color : source_color = vec3(0.62, 0.60, 0.33);
uniform vec3 flower_a : source_color = vec3(0.96, 0.94, 0.84);
uniform vec3 flower_b : source_color = vec3(0.95, 0.88, 0.55);
varying float v_t;
varying vec3 v_col;
varying float v_flower;
varying float v_far;
varying float v_deep;

float at(vec2 xz) { return textureLod(heights, xz / world_size + 0.5, 0.0).r; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }

void vertex() {
	vec3 bit = VERTEX - MODEL_MATRIX[3].xyz; // shape of a flower
	vec2 square = MODEL_MATRIX[3].xz;
	vec2 r = square + UV2;
	vec2 four = floor(r / 4.0 + 0.0001);
	float h1 = fract(CUSTOM0.y + hash(four) * 7.3), h2 = fract(CUSTOM0.z + hash(four + 3.7) * 5.1); // the squares repeat, their blades do not look alike
	r += (vec2(h1, h2) - 0.5) * 0.25;
	float rank = CUSTOM0.x;
	float kind = CUSTOM0.w;
	float y = at(r);
	vec3 eye = CAMERA_POSITION_WORLD;
	float d = distance(vec3(r.x, y, r.y), eye);
	float e = 2.0;
	vec3 up = normalize(vec3(at(r - vec2(e, 0.0)) - at(r + vec2(e, 0.0)), 2.0 * e, at(r - vec2(0.0, e)) - at(r + vec2(0.0, e))));
	float cover = smoothstep(0.15, 0.6, textureLod(density, r / world_size + 0.5, 0.0).r) * smoothstep(0.0, 0.03, slider);
	float lump = noise(r * 1.1);
	float field = noise(r * 0.06) * 0.6 + noise(r * 0.21) * 0.4;
	// how many blades stand here: fewer far away, under trees, on rock and at the water
	float all = min(1.0, pow(near / max(d, 0.1), 1.5));
	float here = mix(1.0, under_trees, cover) * smoothstep(0.66, 0.74, up.y) * smoothstep(0.4, 1.1, y) * amount;
	if (kind > 0.5) {
		all = min(1.0, pow(near * 3.0 / max(d, 0.1), 1.5));
		here *= flowers * smoothstep(0.30, 0.62, noise(r * 0.17 + 40.0) * 0.7 + noise(r * 0.5) * 0.3) * (1.0 - cover) * smoothstep(12.0, 30.0, d); // near by the flowers are models
	}
	float have = all * here;
	float grow = clamp((have - rank) / (have * 0.25 + 1e-5), 0.0, 1.0);
	grow *= 1.0 - smoothstep(reach * 0.7, reach * 0.97, d);
	float wide = pow(1.0 / all, 0.72);
	float len = tall * mix(0.4, 1.25, lump) * mix(0.6, 1.1, h1) * mix(0.75, 1.15, field) * mix(1.0, 0.7, cover) * grow;
	if (kind > 0.5) len = tall * mix(0.85, 1.25, h1) * mix(0.75, 1.1, lump) * grow;
	// blades of one tuft lean the same way
	float turn = noise(r * 0.45) * 12.0 + (h2 - 0.5) * 3.2;
	vec2 dir = vec2(cos(turn), sin(turn));
	float lean = mix(0.25, 1.05, fract(h1 * 7.0)) * (kind > 0.5 ? 0.35 : 1.0);
	float gust = sin(TIME * 1.3 - dot(r, vec2(0.8, 0.6)) * 0.35) * 0.5 + sin(TIME * 2.9 + h1 * 6.0 + r.x) * 0.22 + 0.35;
	vec2 push = vec2(0.8, 0.6) * gust * 0.16;
	float t = UV.y;
	vec2 flat_part = (dir * lean * 0.75 + push) * len * t * t;
	vec3 p = vec3(r.x, y - 0.03, r.y) + vec3(flat_part.x, len * t * (1.0 - 0.32 * lean * t), flat_part.y) + vec3(up.x, 0.0, up.z) * len * t * 0.25;
	float a2 = turn + 1.57 + (h1 - 0.5) * 2.0;
	vec3 side = vec3(cos(a2), 0.0, sin(a2));
	vec3 look = normalize(eye - vec3(r.x, y, r.y));
	side = normalize(mix(side, normalize(cross(vec3(0.0, 1.0, 0.0), look) + vec3(1e-4)) * sign(dot(side, cross(vec3(0.0, 1.0, 0.0), look)) + 1e-3), smoothstep(8.0, 40.0, d)));
	float w = (kind > 0.5 ? 0.0025 : mix(0.0045, 0.0085, h2)) * wide;
	w = max(w, d * 0.00045) * smoothstep(0.0, 0.3, grow);
	p += side * UV.x * w * (1.0 - 0.35 * t);
	if (kind > 1.5) {
		float s = max(mix(0.009, 0.017, h2) * pow(wide, 0.35), d * 0.00055) * grow;
		p += bit * s;
	}
	if (grow <= 0.0) p = vec3(r.x, y - 5.0, r.y);
	VERTEX = p;
	vec3 face = normalize(cross(side, vec3(dir.x * lean * t, 1.0, dir.y * lean * t)));
	face *= sign(face.y + 0.001);
	NORMAL = normalize(up * 1.1 + face * mix(0.7, 0.2, smoothstep(10.0, 80.0, d)) + vec3(dir.x, 0.0, dir.y) * 0.35);
	if (kind > 1.5) NORMAL = normalize(up + bit * 0.8);
	v_t = t;
	v_flower = kind > 1.5 ? 1.0 : 0.0;
	v_deep = mix(0.58, 1.0, smoothstep(0.12, 0.55, lump)) * mix(0.8, 1.1, noise(r * 3.1)); // short grass between the tufts lies in their shade
	v_far = smoothstep(15.0, 120.0, d);
	vec3 c = mix(tip_color, dry_color, smoothstep(0.55, 0.95, fract(h2 * 3.0)) * 0.45 + smoothstep(0.5, 0.8, field) * 0.2);
	c *= mix(0.5, 1.45, h1 * h1 + 0.1) * mix(0.75, 1.15, noise(r * 0.33 + 9.0));
	c.r *= mix(0.82, 1.12, field);
	v_col = kind > 1.5 ? mix(flower_a, flower_b, step(0.72, noise(r * 0.09 + 70.0) + (h1 - 0.5) * 0.3)) : c;
}

void fragment() {
	float up_part = mix(v_t, 0.45 + 0.55 * v_t, v_far);
	vec3 c = v_flower > 0.5 ? v_col : mix(root_color, v_col, smoothstep(0.0, 0.85, up_part));
	float dark = v_flower > 0.5 ? 1.0 : mix(0.24, 1.0, smoothstep(0.05, 0.9, up_part)) * v_deep;
	c *= mix(1.0, 0.72, v_far); // from afar more of the shaded parts is seen
	ALBEDO = c * dark;
	BACKLIGHT = c * dark * (v_flower > 0.5 ? 0.3 : 0.55);
	ROUGHNESS = 0.55;
	SPECULAR = 0.22 * v_t;
	AO = dark;
	AO_LIGHT_AFFECT = 0.4;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}

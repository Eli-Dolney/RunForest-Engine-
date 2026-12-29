// A tree far away: one card that always looks at the camera and shows the picture taken from that side.
// In the shadow of the sun the card looks at the sun instead, so far trees throw real tree shadows.
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, depth_draw_opaque, diffuse_burley;
uniform sampler2DArray colors : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray normals : filter_linear_mipmap, repeat_disable;
uniform vec2 kinds[32]; // height, reach
uniform float cut = 0.40;
uniform float through[32]; // how much sun shines through the leaves of each kind
uniform float variation = 0.16;
uniform float self_shade = 0.52; // share of the sun that reaches a leaf through its own crown
uniform float level = 0.85;  // makes the pictures as bright as the models
uniform float level_needles = 0.62; // needle trees have more dark gaps than a picture can show
uniform float crisp : hint_range(0.0, 1.5) = 1.15; // brings out the clusters of leaves, which a small picture flattens
uniform float gloom = 0.62;   // how dark it is low down between the trees
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
const float EL[4] = {0.0, 0.3839724, 0.7853982, 1.3089969};
varying flat vec4 what;  // kind, fade, row, tone
varying flat vec2 cols;
varying float mixing;
varying vec2 cell;
varying float up_part;
varying vec3 bulge;
varying float sunny;
varying flat float lit;

void vertex() {
	int k = int(INSTANCE_CUSTOM.y + 0.5);
	vec2 hr = kinds[k];
	lit = through[k];
	float size = MODEL_MATRIX[1].y;
	float wide = floor(INSTANCE_CUSTOM.z) * 0.01;
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 mid = foot + vec3(0.0, hr.x * 0.5 * size, 0.0);
	bool sun = PROJECTION_MATRIX[3][3] > 0.5;
	vec3 z = sun ? normalize(INV_VIEW_MATRIX[2].xyz) : normalize(INV_VIEW_MATRIX[3].xyz - mid);
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), z) + vec3(1e-5, 0.0, 0.0));
	vec3 y = cross(z, x);
	float el = asin(clamp(z.y, 0.0, 1.0));
	float spread = (fract(INSTANCE_CUSTOM.w * 7.31) - 0.5) * 0.16; // not all trees change their picture at the same moment
	int row = el + spread < 0.192 ? 0 : (el + spread < 0.585 ? 1 : (el + spread < 1.047 ? 2 : 3));
	// the side of the tree that we look at, in the turned tree
	float az = atan(z.z, z.x) + INSTANCE_CUSTOM.x;
	float a = fract(az / 6.2831853) * 8.0;
	cols = vec2(mod(floor(a), 8.0), mod(floor(a) + 1.0, 8.0));
	mixing = smoothstep(0.25, 0.75, fract(a));
	float hh = hr.x * 0.5 * cos(EL[row]) + hr.y * sin(EL[row]);
	vec2 q = UV * 2.0 - 1.0;
	vec3 w = mid + (x * q.x * hr.y * wide + y * -q.y * hh) * size;
	if (!sun) {
		// The picture looks the same, but the card stands upright at the trunk: leaning back, its foot would poke through the crowns in front.
		vec3 eye = INV_VIEW_MATRIX[3].xyz;
		vec3 n = normalize(mix(vec3(z.x, 0.0, z.z), z, smoothstep(0.55, 0.9, z.y)) + z * 0.05);
		w = eye + (w - eye) * clamp(dot(mid - eye, n) / min(dot(w - eye, n), -0.001), 0.7, 1.4);
	}
	cell = UV;
	what = vec4(float(k), fract(INSTANCE_CUSTOM.z) + (INSTANCE_CUSTOM.z - floor(INSTANCE_CUSTOM.z) < 0.001 ? 1.0 : 0.0), float(row), fract(sin(dot(foot.xz, vec2(12.9898, 78.233))) * 43758.5453));
	up_part = clamp((w.y - foot.y) / (hr.x * size), 0.0, 1.0);
	// the side of the crown away from the sun, and its underside, lie in the crown's own shadow
	vec3 side = (x * q.x * 0.8 + z * 0.35 + vec3(0.0, (up_part - 0.45) * 1.1, 0.0));
	sunny = dot(side, to_sun);
	bulge = to_sun * hr.y * wide * size * 1.15;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(z, 0.0)).xyz;
	TANGENT = (VIEW_MATRIX * vec4(x, 0.0)).xyz;
	BINORMAL = (VIEW_MATRIX * vec4(y, 0.0)).xyz;
}

void fragment() {
	vec2 px = cell * vec2(128.0, 256.0);
	float mip = clamp(0.5 * log2(max(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px))), 1e-9)) - 0.5, 0.0, 5.0);
	vec2 rim = max(vec2(0.02, 0.01), 0.5 * exp2(ceil(mip)) / vec2(128.0, 256.0)); // half a pixel of the small version: beyond it lies the next picture, with the foot of its trunk
	vec2 inside = clamp(cell, rim, 1.0 - rim);
	vec3 ua = vec3((cols.x + inside.x) / 8.0, (what.z + inside.y) / 4.0, what.x);
	vec3 ub = vec3((cols.y + inside.x) / 8.0, ua.y, what.x);
	// Nearly all pixels of the high views pass here, so nothing is read that does not show.
	float dither = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
	if (PROJECTION_MATRIX[3][3] < 0.5 && dither > what.y) discard;
	bool one = mixing < 0.001 || mixing > 0.999;
	vec3 u = mixing < 0.5 ? ua : ub;
	vec4 c = textureLod(colors, u, mip);
	if (!one) c = mix(c, textureLod(colors, mixing < 0.5 ? ub : ua, mip), mixing < 0.5 ? mixing : 1.0 - mixing);
	float a = c.a;
	if (mip < 3.5) { // a finer look at the outline, so that crowns end in leaves and not in round shapes
		a = mix(a, textureLod(colors, u, max(mip - 1.5, 0.0)).a, 0.6 * (1.0 - smoothstep(2.0, 3.5, mip)));
	}
	a *= 1.0 + mip * 0.12; // small versions of the picture lose thin leaves: give them back
	if (a < cut) discard;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	vec3 col = c.rgb / max(c.a, 0.05); // premultiplied pictures
	if (mip < 4.0) { // not for the furthest trees, which would flicker
		vec4 wide_c = textureLod(colors, u, min(mip + 2.5, 5.0));
		vec3 weight = vec3(0.3, 0.59, 0.11);
		col *= mix(1.0, clamp(dot(col, weight) / max(dot(wide_c.rgb, weight) / max(wide_c.a, 0.05), 0.002), 0.45, 1.8), crisp * (1.0 - smoothstep(2.0, 4.0, mip)));
	}
	float tone = 1.0 + (what.w - 0.5) * 2.0 * variation;
	col *= tone;
	col.r *= 1.0 + (fract(what.w * 7.13) - 0.5) * variation;
	if (lit >= 0.3) col *= mix(vec3(1.0), vec3(0.94, 1.0, 1.1), smoothstep(1.1, 0.95, col.r / max(col.g, 0.001))); // the models gleam a little, which takes yellow out of green leaves
	float low = mix(1.0 - gloom, 1.0, smoothstep(0.05, 0.85, up_part));
	ALBEDO = clamp(col * low * (lit > 0.05 && lit < 0.3 ? level_needles : level), 0.0, 1.0);
	vec4 n = textureLod(normals, u, mip);
	if (!one) n = mix(n, textureLod(normals, mixing < 0.5 ? ub : ua, mip), mixing < 0.5 ? mixing : 1.0 - mixing);
	vec3 v = normalize(n.rgb / max(c.a, 0.05) * 2.0 - 1.0 + vec3(0.0, 0.0, 0.15));
	NORMAL = normalize(TANGENT * v.x + BINORMAL * v.y + normalize(cross(TANGENT, BINORMAL)) * v.z);
	LIGHT_VERTEX = VERTEX + (VIEW_MATRIX * vec4(bulge, 0.0)).xyz; // the card must not stand in its own shadow
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	AO = low;
	AO_LIGHT_AFFECT = 0.25;
	BACKLIGHT = vec3(lit);
}

void light() {
	float own = self_shade * smoothstep(-0.75, 0.75, sunny) * 1.55;
	float nl = dot(NORMAL, LIGHT);
	float on = max(nl, 0.0) * own + max(0.25 - nl * 0.5, 0.0) * BACKLIGHT.r * own;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * on / PI;
}

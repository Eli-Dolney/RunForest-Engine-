shader_type spatial;
render_mode diffuse_burley, skip_vertex_transform;
uniform sampler2D heights : filter_linear, repeat_disable;
uniform sampler2D density : filter_linear, repeat_disable;
uniform float world_size = 4096.0;
uniform float px = 2048.0;
uniform sampler2D c0 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n0 : hint_normal, filter_linear_mipmap_anisotropic; uniform vec3 t0 : source_color = vec3(1.0);
uniform sampler2D c1 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n1 : hint_normal, filter_linear_mipmap_anisotropic; uniform vec3 t1 : source_color = vec3(1.0);
uniform sampler2D c2 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n2 : hint_normal, filter_linear_mipmap_anisotropic; uniform vec3 t2 : source_color = vec3(1.0);
uniform sampler2D c3 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n3 : hint_normal, filter_linear_mipmap_anisotropic; uniform vec3 t3 : source_color = vec3(1.0);
uniform sampler2D c4 : source_color, filter_linear_mipmap_anisotropic; uniform sampler2D n4 : hint_normal, filter_linear_mipmap_anisotropic; uniform vec3 t4 : source_color = vec3(1.0);
uniform vec3 canopy : source_color = vec3(0.15, 0.2, 0.11);
uniform vec3 meadow : source_color = vec3(0.3, 0.36, 0.16);
uniform float slider = 0.2;
uniform float metres = 3.0;
uniform float lush = 0.0; // 1 = the clearings are covered by real blades of grass
varying vec3 w;

float at(vec2 xz) { return textureLod(heights, xz / world_size + 0.5, 0.0).r; }

void vertex() {
	// COLOR.r = size of the squares of this ring, COLOR.g = 1 at its outer edge, where it takes the shape of the next, coarser ring
	float s = MODEL_MATRIX[0].x;
	vec2 g = VERTEX.xz;
	vec2 odd = mod(abs(g), 2.0);
	float m = smoothstep(0.75, 0.97, max(abs(g.x), abs(g.y)) / 64.0);
	vec2 p = (g - odd * sign(g) * m) * s + MODEL_MATRIX[3].xz;
	p = clamp(p, vec2(-0.5 * world_size), vec2(0.5 * world_size));
	w = vec3(p.x, at(p), p.y);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	TANGENT = (VIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	BINORMAL = (VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y); }

void fragment() {
	float e = world_size / px;
	float d = length(VERTEX);
	vec3 n = normalize(vec3(at(w.xz - vec2(e, 0.0)) - at(w.xz + vec2(e, 0.0)), 2.0 * e, at(w.xz - vec2(0.0, e)) - at(w.xz + vec2(0.0, e))));
	float big = noise(w.xz * 0.045) * 0.6 + noise(w.xz * 0.21) * 0.4;
	float fine = noise(w.xz * 1.3);
	float cover = smoothstep(0.12, 0.5, texture(density, w.xz / world_size + 0.5).r + (fine - 0.5) * 0.2) * smoothstep(0.0, 0.03, slider);
	float k3 = smoothstep(0.80, 0.70, n.y + (fine - 0.5) * 0.08);
	float k4 = smoothstep(1.1, 0.5, w.y + (big - 0.5) * 0.8);
	float k1 = smoothstep(0.45, 0.62, big + (fine - 0.5) * 0.25);
	vec2 u = w.xz / metres;
	vec2 u2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * w.xz / (metres * 5.3);
	float far = smoothstep(8.0, 45.0, d) * 0.65; // a second, larger scale hides that the pictures repeat
	vec3 a0 = mix(texture(c0, u).rgb, texture(c0, u2).rgb, far) * t0; vec3 m0 = texture(n0, u).rgb;
	vec3 a1 = mix(texture(c1, u).rgb, texture(c1, u2).rgb, far) * t1; vec3 m1 = texture(n1, u).rgb;
	vec3 a2 = mix(texture(c2, u).rgb, texture(c2, u2).rgb, far) * t2; vec3 m2 = texture(n2, u).rgb;
	vec3 a3 = mix(texture(c3, u * 0.5).rgb, texture(c3, u2).rgb, far) * t3; vec3 m3 = texture(n3, u * 0.5).rgb;
	vec3 a4 = texture(c4, u).rgb * t4; vec3 m4 = texture(n4, u).rgb;
	vec3 a = mix(mix(a2, mix(a0, a1, k1), cover), a3, k3);
	vec3 m = mix(mix(m2, mix(m0, m1, k1), cover), m3, k3);
	a = mix(a, a4, k4);
	m = mix(m, m4, k4);
	a *= 0.8 + 0.4 * big;
	// under the trees, and far away where not every tree is drawn, the ground takes the colour of the treetops
	float roof = cover * clamp(slider * 14.0, 0.0, 1.0) * (1.0 - k3);
	// clearings take the colour of the grass that is no longer drawn there
	a = mix(a, meadow * (0.65 + 0.35 * noise(w.xz * 0.9) + 0.45 * big), (1.0 - cover) * (1.0 - k3) * (1.0 - k4) * mix(smoothstep(18.0, 55.0, d) * 0.8, 0.95, lush));
	a *= mix(1.0, mix(0.13, 1.0, smoothstep(12.0, 260.0, d)), lush * (1.0 - cover) * (1.0 - k3) * (1.0 - k4)); // between the blades it is dark
	a = mix(a, canopy * (0.7 + 0.6 * noise(w.xz * 0.16)), roof * smoothstep(120.0, 420.0, d) * 0.9);
	if (w.y < 0.0) a *= mix(0.65, 0.2, smoothstep(0.0, -3.0, w.y));
	vec2 t = (m.xy * 2.0 - 1.0) * vec2(1.0, -1.0) * 0.9 * (1.0 - smoothstep(20.0, 90.0, d));
	n = normalize(n + vec3(t.x, 0.0, t.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = a;
	ROUGHNESS = mix(0.95, 0.55, k4 * smoothstep(0.35, 0.0, w.y));
	SPECULAR = 0.25;
	AO = 1.0 - 0.35 * roof;
	AO_LIGHT_AFFECT = 0.2;
}

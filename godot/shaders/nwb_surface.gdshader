// Bark, wood, rock and ground. Bark and twigs move with the leaves; wind_strength is 0 for rock and ground.
// Three things keep it from looking like a repeated picture: a second layer of the same scan at another size (untile), slow light and dark
// patches (macro), and moss, needles or snow that lies on top of rocks and round the foot of trees (cover_*).
shader_type spatial;
render_mode diffuse_burley;
#include "nwb_wind.gdshaderinc"

uniform sampler2D base_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // green = shade, alpha = smoothness
uniform vec3 tint : source_color = vec3(1.0);
uniform float variation : hint_range(0.0, 0.5) = 0.10;
uniform float normal_depth : hint_range(0.0, 3.0) = 1.2;
uniform float untile : hint_range(0.0, 1.0) = 0.0;
uniform float macro : hint_range(0.0, 1.0) = 0.0;
group_uniforms cover;
uniform sampler2D cover_color : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float cover_top : hint_range(0.0, 1.0) = 0.0; // how much lies on faces that look up
uniform float cover_foot : hint_range(0.0, 1.0) = 0.0; // how much climbs up from the ground
uniform float cover_height : hint_range(0.0, 8.0) = 1.2; // how high it climbs, in metres
uniform float cover_tile : hint_range(0.5, 8.0) = 2.0;
group_uniforms;

group_uniforms forest;
uniform sampler2D forest_map : hint_default_black, filter_linear, repeat_disable; // where the forest is dense
uniform float forest_size = 1.0; // metres
uniform float forest_shade : hint_range(0.0, 1.0) = 0.0; // share of the light of the sky that the crowns keep from the trunks
group_uniforms;

varying float v_roof;
varying float v_tone;
varying float v_high;
varying vec3 v_world;
varying vec3 v_up;

void vertex() {
	v_high = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	VERTEX = nwb_wind(VERTEX, NORMAL, COLOR, MODEL_MATRIX, TIME);
	v_tone = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_up = MODEL_NORMAL_MATRIX * NORMAL;
	v_roof = forest_shade > 0.0 ? forest_shade * smoothstep(0.1, 0.6, textureLod(forest_map, MODEL_MATRIX[3].xz / forest_size + 0.5, 0.0).r) * (1.0 - smoothstep(5.0, 16.0, v_high)) : 0.0;
}

float light_of(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

void fragment() {
	vec3 c = texture(base_color, UV).rgb;
	vec3 n = texture(normal_map, UV).rgb;
	vec4 m = texture(mask_map, UV);
	float slow = 0.5;
	if (untile + macro + cover_top + cover_foot > 0.0) {
		float mean = max(light_of(textureLod(base_color, UV, 12.0).rgb), 0.01);
		slow = clamp(0.5 + 0.9 * (light_of(textureLod(base_color, UV * 0.113 + 0.37, 3.0).rgb) / mean - 1.0) + 0.7 * (light_of(textureLod(base_color, UV.yx * 0.031 + 0.11, 2.0).rgb) / mean - 1.0), 0.0, 1.0);
		if (untile > 0.0) {
			vec2 u = UV * 0.71 + 0.43;
			vec3 c2 = texture(base_color, u).rgb;
			float k = untile * smoothstep(0.35, 0.65, slow + (light_of(c2) - light_of(c)) * 0.8);
			c = mix(c, c2, k);
			n = mix(n, texture(normal_map, u).rgb, k);
			m = mix(m, texture(mask_map, u), k);
		}
		c *= mix(1.0, 0.62 + 0.76 * slow, macro);
	}
	c *= tint * (1.0 + (v_tone - 0.5) * 2.0 * variation);
	float rough = 1.0 - m.a;
	if (cover_top + cover_foot > 0.0) {
		vec3 up = normalize(v_up);
		float grain = (1.0 - m.g) * 0.35 + (slow - 0.5) * 1.1;
		float lie = cover_top * smoothstep(0.80 - cover_top * 0.35, 0.98, up.y + grain * 0.55);
		float foot = cover_foot * smoothstep(0.35, 0.75, 1.0 - v_high / max(cover_height * (0.6 + 0.8 * v_tone), 0.01) + grain);
		float k = clamp(max(lie, foot), 0.0, 1.0);
		vec3 w = abs(up);
		vec2 u = w.y > 0.6 ? v_world.xz : (w.x > w.z ? v_world.zy : v_world.xy);
		c = mix(c, texture(cover_color, u / cover_tile).rgb * (0.75 + 0.5 * m.g), k);
		rough = mix(rough, 0.95, k);
		n = mix(n, vec3(0.5, 0.5, n.z), k * 0.55);
	}
	ALBEDO = c * mix(0.55, 1.0, COLOR.a);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = normal_depth;
	ROUGHNESS = clamp(rough, 0.2, 1.0);
	METALLIC = m.r;
	SPECULAR = 0.35;
	AO = m.g * (1.0 - v_roof);
	AO_LIGHT_AFFECT = 0.35;
}

// The flat trees of the farthest detail level (_LOD3). Same as nwb_foliage, but every card is only seen from its front.
shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_burley;
#include "nwb_wind.gdshaderinc"

uniform sampler2D base_color : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D mask_map : hint_default_white, filter_linear_mipmap, repeat_disable; // green = shade, alpha = smoothness
uniform vec3 tint : source_color = vec3(1.0);
uniform float cut : hint_range(0.0, 1.0) = 0.40;
uniform float light_through : hint_range(0.0, 1.0) = 0.42;
uniform float variation : hint_range(0.0, 0.5) = 0.16;
uniform float edge_fade : hint_range(0.0, 1.0) = 1.0; // hides cards that are seen from the side

varying float v_shade;
varying float v_tone;

void vertex() {
	VERTEX = nwb_wind(VERTEX, NORMAL, COLOR, MODEL_MATRIX, TIME);
	v_shade = COLOR.a;
	v_tone = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 px = UV * vec2(textureSize(base_color, 0));
	float mip = max(0.0, 0.25 * log2(max(dot(dFdx(px), dFdx(px)) * dot(dFdy(px), dFdy(px)), 1e-9)));
	mip = clamp(mip - 0.8, 0.0, 7.0);
	vec4 c = textureLod(base_color, UV, mip); // own mip level: leaf cards are often seen at a flat angle, where the usual choice blurs the leaves away
	float a = c.a * (mip < 6.0 ? mix(1.0, 0.82, min(mip * 0.5, 1.0)) : min(0.82 + (mip - 6.0) * 0.18, 1.35)); // small mip levels gain leaf area: keeps far crowns as airy as near ones
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (PROJECTION_MATRIX[3][3] < 0.5) { // not while drawing the shadow of the sun
		a *= mix(1.0, smoothstep(0.10, 0.35, abs(dot(flat_n, normalize(VERTEX)))), edge_fade);
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL; // the normals follow the shape of the crown, so they stay the same on both sides of a leaf
	}
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	float tone = 1.0 + (v_tone - 0.5) * 2.0 * variation;
	vec3 col = c.rgb * tint * tone;
	col.r *= 1.0 + (fract(v_tone * 7.13) - 0.5) * variation;
	vec4 m = texture(mask_map, UV);
	float shade = mix(0.36, 1.0, v_shade);
	ALBEDO = col * shade;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = clamp(1.0 - m.a, 0.35, 1.0);
	SPECULAR = 0.25;
	AO = m.g * shade;
	AO_LIGHT_AFFECT = 0.25;
	BACKLIGHT = col * light_through * shade;
}

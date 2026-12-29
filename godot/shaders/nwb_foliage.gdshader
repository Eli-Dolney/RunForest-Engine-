// Leaves, needles, grass and flowers: cut out by the alpha of BaseColor, light shines through, moves in the wind.
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, diffuse_burley;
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
varying float v_branch;

void vertex() {
	VERTEX = nwb_wind(VERTEX, NORMAL, COLOR, MODEL_MATRIX, TIME);
	v_shade = COLOR.a;
	v_branch = fract(COLOR.g * 5.37); // every branch has its own tone
	v_tone = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 px = UV * vec2(textureSize(base_color, 0));
	float mip = max(0.0, 0.25 * log2(max(dot(dFdx(px), dFdx(px)) * dot(dFdy(px), dFdy(px)), 1e-9)));
	mip = clamp(mip - 0.8, 0.0, 7.0);
	vec4 c = textureLod(base_color, UV, mip); // own mip level: leaf cards are often seen at a flat angle, where the usual choice blurs the leaves away
	float la = mix(c.a, textureLod(base_color, UV, max(mip - 1.4, 0.0)).a, 0.65 * smoothstep(0.0, 1.5, mip)); // a finer look at the outline, so that needles and leaves do not melt into one plate
	float a = la * (mip < 6.0 ? mix(1.0, 0.82, min(mip * 0.5, 1.0)) : min(0.82 + (mip - 6.0) * 0.18, 1.35)); // small mip levels gain leaf area: keeps far crowns as airy as near ones
	vec3 flat_n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (PROJECTION_MATRIX[3][3] < 0.5) { // not while drawing the shadow of the sun
		float away = length(VERTEX);
		float side_on = abs(dot(flat_n, VERTEX / away));
		float beside = 1.0 - smoothstep(30.0, 90.0, away); // a card seen from the side turns into long streaks; it covers little, so it is hardly missed
		vec2 broad = mix(vec2(0.10, 0.28), vec2(0.24, 0.5), step(0.3, light_through)); // needles may be thin streaks, leaves may not
		a *= mix(1.0, smoothstep(mix(0.02, broad.x, beside), mix(0.12, broad.y, beside), side_on), edge_fade);
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL; // the normals follow the shape of the crown, so they stay the same on both sides of a leaf
	}
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	float tone = 1.0 + (v_tone - 0.5) * 2.0 * variation + (v_branch - 0.5) * variation;
	vec3 col = c.rgb * tint * tone;
	col.b *= 1.0 + (fract(v_branch * 3.7) - 0.5) * variation;
	col.r *= 1.0 + (fract(v_tone * 7.13) - 0.5) * variation;
	vec4 m = texture(mask_map, UV);
	float shade = mix(0.34, 1.0, v_shade);
	col *= mix(1.0, m.g, 0.35);
	ALBEDO = col * shade;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = clamp(1.0 - m.a, 0.45, 1.0);
	SPECULAR = 0.12;
	AO = m.g * shade;
	AO_LIGHT_AFFECT = 0.45;
	BACKLIGHT = col * light_through * shade;
}

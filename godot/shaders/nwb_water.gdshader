// Lake water: dark and clear, small moving waves, foam-free shore that fades out where it is shallow.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D waves : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 deep : source_color = vec3(0.012, 0.045, 0.045);
uniform vec3 shallow : source_color = vec3(0.10, 0.17, 0.12);
uniform float clearness = 1.6;
uniform float wave_height : hint_range(0.0, 1.0) = 0.22;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float thick = max(0.0, VERTEX.z - p.z / p.w);
	float k = 1.0 - exp(-thick / clearness);
	vec2 u = w.xz;
	vec3 a = texture(waves, u * 0.11 + TIME * vec2(0.013, 0.008)).rgb + texture(waves, u.yx * 0.047 - TIME * vec2(0.006, 0.011)).rgb;
	NORMAL_MAP = a * 0.5;
	NORMAL_MAP_DEPTH = wave_height;
	ALBEDO = mix(shallow, deep, k);
	ALPHA = clamp(mix(0.25, 0.97, k) * smoothstep(0.0, 0.12, thick), 0.0, 1.0);
	ROUGHNESS = 0.05;
	SPECULAR = 0.5;
}

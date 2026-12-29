// Used only while taking the far-away pictures: flat colour, or the direction a leaf faces.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled, ambient_light_disabled;
uniform sampler2D base_color : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float cut = 0.0;
uniform bool normals = false;
uniform bool deep = false; // how far a leaf reaches towards the viewer, 0 to 1
instance uniform vec3 place; // height of the middle, and 1 / size
uniform sampler2D mask_map : hint_default_white, filter_linear_mipmap, repeat_enable; // green = shade between the leaves
uniform float mask_part = 0.0;
uniform float darkest = 0.34; // what the vertex colour does to the deepest leaves; the same number as in the shader of the near tree
uniform bool shade_in_alpha = true;
instance uniform vec3 rx;
instance uniform vec3 ry;
instance uniform vec3 rz;
varying vec3 vn;
varying float vd;
void vertex() { vn = vec3(dot(rx, NORMAL), dot(ry, NORMAL), dot(rz, NORMAL)); vd = dot(rz, VERTEX - vec3(0.0, place.x, 0.0)) * place.y * 0.5 + 0.5; }
void fragment() {
	vec4 c = texture(base_color, UV);
	if (cut > 0.0 && c.a < cut) discard;
	float shade = shade_in_alpha ? mix(darkest, 1.0, COLOR.a) : 1.0;
	shade *= mix(1.0, texture(mask_map, UV).g, mask_part);
	ALBEDO = deep ? vec3(vd) : normals ? normalize(vn) * 0.5 + 0.5 : c.rgb * tint * shade;
}

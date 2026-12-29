// Second step of the far-away pictures: leaves that lie deeper in the crown than what is around them get darker.
shader_type canvas_item;
render_mode blend_disabled, unshaded;
uniform sampler2D picture : filter_nearest;
uniform sampler2D deep : filter_linear; // red = how far towards the viewer, multiplied by nothing
uniform vec2 grid = vec2(8.0, 4.0);
uniform float strength = 0.9;
void fragment() {
	vec4 c = texture(picture, UV);
	float d = texture(deep, UV).r;
	vec2 cell = floor(UV * grid);
	float hidden = 0.0;
	float all = 0.0;
	for (int i = 0; i < 48; i++) {
		float r = sqrt((float(i) + 0.5) / 48.0);
		float a = float(i) * 2.3999632;
		vec2 q = UV + vec2(cos(a), sin(a) * 0.5) * r * 0.30 / grid.x; // half as high: the pictures are narrow
		float w = 1.2 - r;
		all += w;
		if (floor(q * grid) == cell) {
			vec4 o = texture(deep, q);
			hidden += w * o.a * smoothstep(0.02, 0.30, o.r / max(o.a, 0.01) - d);
		}
	}
	hidden /= all;
	COLOR = vec4(c.rgb * pow(1.0 - hidden, 1.0 + 2.0 * strength), c.a);
}

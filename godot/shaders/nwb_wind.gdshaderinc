// Wind of NorthwoodsBayKit. Uses the vertex colour of the models:
// red = sway of the whole plant (0 at the foot), green = its own moment for every branch, blue = flutter at the leaf edge.
group_uniforms wind;
uniform float wind_strength : hint_range(0.0, 3.0) = 1.0;
uniform vec2 wind_direction = vec2(0.8, 0.6);
uniform float wind_speed : hint_range(0.0, 3.0) = 1.0;
group_uniforms;

vec3 nwb_wind(vec3 v, vec3 n, vec4 c, mat4 model, float t) {
	vec3 origin = model[3].xyz;
	vec2 d = normalize(wind_direction);
	float time = t * wind_speed;
	float place = dot(origin.xz, d) * 0.07;
	float gust = 0.55 + 0.45 * sin(time * 0.37 - place * 1.7) * sin(time * 0.23 - place);
	float tall = 0.05 + abs(v.y) * 0.016;
	float sway = (0.45 + 0.55 * sin(time * 1.05 - place * 6.0 + origin.x) + 0.18 * sin(time * 2.3 + origin.z)) * gust;
	vec3 push = vec3(d.x, 0.0, d.y) * sway * tall * c.r;
	push.y -= dot(push, push) * 0.08;
	float a = c.g * 6.2831;
	float bough = sin(time * 1.9 + a) * 0.035 * c.b * c.r;
	float leaf = sin(time * 6.5 + a * 7.0 + (v.x + v.y + v.z) * 2.0) * 0.012 * c.b * gust;
	// the push is meant in the world, so turn it back into the space of the model
	vec3 w = push + vec3(0.0, bough, 0.0);
	vec3 local = (vec4(w, 0.0) * model).xyz / max(dot(model[0].xyz, model[0].xyz), 1e-4);
	return v + (local + n * leaf) * wind_strength;
}

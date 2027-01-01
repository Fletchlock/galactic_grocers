shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float intensity : hint_range(0.0, 2.0) = 0.68;
uniform float speed : hint_range(0.0, 2.0) = 0.35;
uniform vec3 lower_color : source_color = vec3(0.21, 0.95, 0.71);
uniform vec3 upper_color : source_color = vec3(0.55, 0.37, 0.98);

float hash(float x) {
	return fract(sin(x) * 4375.5453);
}

float noise_line(float x) {
	float base = floor(x);
	return mix(hash(base), hash(base + 1.0), smoothstep(0.0, 1.0, fract(x)));
}

// The narrow lower edge glows through long, tilted strands of light.
vec3 curtain(vec2 uv, float t) {
	float x = uv.x + 0.055 * uv.y + 0.018 * sin(uv.x * 15.0 + t);
	float fold = sin(11.0 * x + t * 0.6) + 0.38 * sin(24.0 * x - t);
	float height = uv.y - 0.29 - 0.085 * fold - 0.07 * noise_line(x * 11.0 + t);
	float veil = smoothstep(-0.045, 0.018, height) * exp(-max(height, 0.0) * 7.0);
	float strands = noise_line(x * 186.0 - t * 1.7);
	float light = (0.42 + 0.58 * strands) * (0.35 + 0.65 * noise_line(x * 32.0 + t));
	return mix(lower_color, upper_color, smoothstep(0.0, 0.32, height)) * veil * light;
}

void fragment() {
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float t = TIME * speed;
	vec2 edge = smoothstep(vec2(0.0), vec2(0.19, 0.12), min(uv, 1.0 - uv));
	vec3 glow = curtain(uv, t) + 0.48 * curtain(vec2(1.0 - uv.x, uv.y - 0.16), t * 0.72 + 3.0);
	ALBEDO = glow * intensity * edge.x * edge.y;
	ALPHA = 1.0;
}

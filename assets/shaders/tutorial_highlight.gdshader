shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never;

uniform vec4 highlight_color : source_color = vec4(0.1, 0.8, 1.0, 1.0);
uniform float pulse_speed = 2.5;
uniform float intensity = 1.5;

void fragment() {
	float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed);

	ALBEDO = highlight_color.rgb;
	EMISSION = highlight_color.rgb * intensity;
	ALPHA = mix(0.08, 0.25, pulse);
}
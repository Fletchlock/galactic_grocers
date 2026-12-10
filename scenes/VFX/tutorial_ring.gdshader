shader_type spatial;

render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform float visibility_amount : hint_range(0.0, 1.0) = 1.0;

uniform vec4 ring_color : source_color = vec4(0.1, 0.8, 1.0, 1.0);
uniform float emission_strength : hint_range(0.0, 10.0) = 3.0;

uniform float pulse_speed : hint_range(0.0, 10.0) = 1.5;
uniform float pulse_strength : hint_range(0.0, 1.0) = 0.25;

void fragment() {
	float pulse = 1.0 + sin(TIME * pulse_speed)
		* pulse_strength;

	ALBEDO = ring_color.rgb;
	EMISSION = ring_color.rgb * emission_strength * pulse;
	ALPHA = visibility_amount;
}
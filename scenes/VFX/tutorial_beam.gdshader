shader_type spatial;

render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform float visibility_amount : hint_range(0.0, 1.0) = 1.0;

uniform vec4 beam_color : source_color = vec4(0.1, 0.8, 1.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.2;
uniform float emission_strength : hint_range(0.0, 10.0) = 2.0;
uniform float edge_softness : hint_range(0.0, 4.0) = 1.5;

uniform float pulse_speed : hint_range(0.0, 10.0) = 1.5;
uniform float pulse_strength : hint_range(0.0, 1.0) = 0.15;

uniform float flow_speed : hint_range(0.0, 5.0) = 0.5;
uniform float band_count : hint_range(1.0, 20.0) = 6.0;
uniform float band_strength : hint_range(0.0, 1.0) = 0.2;

void fragment() {
	float height = 1.0 - UV.y;

	float height_fade = pow(1.0 - height, 1.5);

	float pulse = 1.0 + sin(TIME * pulse_speed)
		* pulse_strength;

	float bands = sin(
		(height * band_count - TIME * flow_speed)
		* 6.283185
	);

	bands = (bands + 1.0) * 0.5;

	float intensity = 1.0 + bands * band_strength;

	ALBEDO = beam_color.rgb;
	EMISSION = beam_color.rgb * emission_strength * intensity;
	
	float edge_fade = pow(
		abs(dot(normalize(NORMAL), normalize(VIEW))),
		edge_softness
	);
	
	ALPHA = clamp(
		opacity * height_fade * pulse * intensity
		* edge_fade * visibility_amount,
		0.0,
		1.0
	);
}
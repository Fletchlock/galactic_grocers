shader_type spatial;

render_mode blend_mix, depth_prepass_alpha, cull_back;

uniform vec4 glass_color : source_color = vec4(0.82, 0.94, 0.96, 1.0);

uniform float base_alpha : hint_range(0.0, 1.0, 0.01) = 0.06;
uniform float edge_alpha : hint_range(0.0, 1.0, 0.01) = 0.55;

uniform float fresnel_power : hint_range(0.1, 8.0, 0.1) = 2.5;
uniform float edge_brightness : hint_range(0.0, 2.0, 0.01) = 0.15;

uniform float roughness : hint_range(0.0, 1.0, 0.01) = 0.08;
uniform float specular : hint_range(0.0, 1.0, 0.01) = 0.65;


void fragment() {
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, fresnel_power);

	ALBEDO = glass_color.rgb;
	METALLIC = 0.0;
	ROUGHNESS = roughness;
	SPECULAR = specular;

	ALPHA = mix(base_alpha, edge_alpha, fresnel);

	EMISSION = glass_color.rgb * fresnel * edge_brightness;
}

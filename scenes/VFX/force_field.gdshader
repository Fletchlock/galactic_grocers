shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

group_uniforms Appearance;

uniform vec4 field_color : source_color = vec4(0.0, 0.65, 1.0, 1.0);
uniform vec4 energy_color : source_color = vec4(0.3, 1.0, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.8, 1.0, 1.0, 1.0);

uniform float emission_strength : hint_range(0.0, 15.0) = 3.5;
uniform float opacity : hint_range(0.0, 1.0) = 0.85;
uniform float field_strength : hint_range(0.0, 1.0) = 1.0;

group_uniforms Hexagons;

uniform float hex_density : hint_range(1.0, 30.0) = 5.0;
uniform float hex_thickness : hint_range(0.001, 0.1) = 0.018;
uniform float hex_glow : hint_range(0.0, 3.0) = 0.65;
uniform float cell_fill : hint_range(0.0, 1.0) = 0.08;
uniform float cell_pulse_speed : hint_range(0.0, 10.0) = 2.0;

group_uniforms Energy;

uniform float sweep_speed : hint_range(0.0, 3.0) = 0.35;
uniform float sweep_intensity : hint_range(0.0, 5.0) = 1.5;
uniform float sweep_width : hint_range(0.01, 0.5) = 0.12;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.15;
uniform float flicker_strength : hint_range(0.0, 0.5) = 0.05;

group_uniforms Border;

uniform vec2 field_size = vec2(1.8, 2.4);

uniform float corner_width : hint_range(0.001, 1.0, 0.001) = 0.575;
uniform float corner_height : hint_range(0.001, 1.0, 0.001) = 0.2;

uniform float border_width : hint_range(0.001, 0.5) = 0.12;
uniform float border_intensity : hint_range(0.0, 5.0) = 0.8;

group_uniforms;

// Full preview in the editor. Each instance drives its own response in game.
instance uniform float proximity = 1.0;
instance uniform vec2 focus_point = vec2(0.0, 1.2);
instance uniform vec2 impact_point = vec2(0.0);
instance uniform float impact_age = 1.0;

varying vec3 local_position;


float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);

	return fract(p.x * p.y);
}


vec4 hex_coordinates(vec2 p) {
	vec2 spacing = vec2(1.0, 1.7320508);
	vec2 half_spacing = spacing * 0.5;

	vec2 a = mod(p, spacing) - half_spacing;
	vec2 b = mod(p - half_spacing, spacing) - half_spacing;

	vec2 nearest = dot(a, a) < dot(b, b) ? a : b;
	vec2 cell_id = p - nearest;

	return vec4(nearest, cell_id);
}


float hex_distance(vec2 p) {
	p = abs(p);

	return max(
		p.x,
		dot(p, vec2(0.5, 0.8660254))
	);
}


void vertex() {
	local_position = VERTEX;
}


void fragment() {
	vec2 p = local_position.xy;
	float t = TIME;

	// Hexagonal grid.
	vec4 hex = hex_coordinates(p * hex_density);

	float dist = hex_distance(hex.xy);
	float edge = abs(0.5 - dist);
	float aa = max(fwidth(dist), 0.0001);

	float grid = 1.0 - smoothstep(
		hex_thickness,
		hex_thickness + aa,
		edge
	);

	float glow = exp(-edge * 22.0) * hex_glow;

	// Independent energy fluctuations per cell.
	float random_cell = hash21(floor(hex.zw * 100.0 + 0.5));

	float pulse = 0.5 + 0.5 * sin(
		t * cell_pulse_speed
		+ random_cell * 6.2831853
	);

	float cell_energy = 0.35 + pulse * 0.65;

	// Occasional bright individual cells.
	float spark = pow(
		max(0.0, sin(t * 1.7 + random_cell * 173.0)),
		24.0
	);

	spark *= smoothstep(0.8, 1.0, random_cell);

	// Travelling energy sweep.
	float normalized_y = p.y / field_size.y;

	float sweep_position = fract(t * sweep_speed) * 1.6 - 0.3;

	float sweep_distance = abs(
		normalized_y - sweep_position
	);

	float sweep = exp(
		-pow(sweep_distance / sweep_width, 2.0)
	);

	// Secondary narrow energy wave.
	float secondary_sweep = exp(
		-abs(normalized_y - sweep_position + 0.09) * 100.0
	);

	// Fine holographic scan lines.
	float scanlines = sin(
		p.y * 210.0 - t * 5.0
	) * 0.5 + 0.5;

		// Perimeter illumination.
	float half_width = field_size.x * 0.5;

	// Distance from the straight edges.
	float side_dist = half_width - abs(p.x);
	float bottom_dist = p.y;
	float top_dist = field_size.y - p.y;

	// Distance from the angled upper corners.
	vec2 corner_normal = normalize(
		vec2(corner_height, corner_width)
	);

	float angled_dist = dot(
		vec2(
			half_width - abs(p.x),
			field_size.y - p.y
		),
		corner_normal
	) - corner_width * corner_normal.x;

	// Find the closest perimeter edge.
	float nearest_border = min(
		min(side_dist, bottom_dist),
		min(top_dist, angled_dist)
	);

	nearest_border = max(0.0, nearest_border);

	// Soft energy glow.
	float border = exp(
		-nearest_border / border_width * 3.0
	);

	// Bright energy core.
	float border_core = exp(
		-nearest_border * 140.0
	);

	// Animated perimeter.
	float border_pulse = 0.85
		+ 0.15 * sin(t * 3.0);

	// Electrical instability.
	float flicker = 1.0 - flicker_strength * (
		0.5 + 0.5 * sin(t * 73.0) * sin(t * 39.0)
	);

	// Assemble the field.
	vec3 color = field_color.rgb * cell_fill * cell_energy;

	color += field_color.rgb * glow * cell_energy;

	color += energy_color.rgb * grid * cell_energy;

	color += energy_color.rgb * spark * 0.45;

	color += energy_color.rgb
		* sweep
		* sweep_intensity
		* (grid + glow + 0.08);

	color += core_color.rgb
		* secondary_sweep
		* 0.35;

	color += field_color.rgb
		* scanlines
		* scanline_strength
		* 0.15;

	color += energy_color.rgb
		* border
		* border_intensity
		* border_pulse;

	color += core_color.rgb * border_core * 1.5;

	// Reveal individual cells around the subject as the field wakes up.
	float reach = mix(0.15, 1.65, proximity);
	float radius = length(p - focus_point) + (random_cell - 0.5) * 0.10;
	float reveal = proximity * (1.0 - smoothstep(reach * 0.4, reach, radius));
	float wave = length(p - impact_point) - impact_age * 4.0;
	float ring = exp(-abs(wave) * 22.0) * (1.0 - impact_age);
	float flash = 1.0 - smoothstep(0.0, 0.22, impact_age);
	color = mix(color, vec3(1.0, 0.16, 0.035) * (grid + glow + 0.12), flash);
	color *= reveal;
	color += core_color.rgb * ring * (0.4 + glow + grid);

	ALBEDO = color
		* emission_strength
		* flicker
		* field_strength;

	ALPHA = opacity * field_strength;
}

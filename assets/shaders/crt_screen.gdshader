shader_type spatial;
render_mode unshaded;


// Screen appearance
group_uniforms Screen;
uniform vec4 screen_color : source_color = vec4(0.005, 0.035, 0.015, 1.0);
uniform vec4 text_color : source_color = vec4(0.1, 1.0, 0.35, 1.0);
uniform float screen_glow : hint_range(0.0, 5.0) = 0.3;
uniform float text_glow : hint_range(0.0, 10.0) = 2.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.65;


// Scrolling code
group_uniforms Code;
uniform float columns : hint_range(5.0, 80.0, 1.0) = 28.0;
uniform float rows : hint_range(5.0, 60.0, 1.0) = 22.0;
uniform float scroll_speed : hint_range(0.0, 1.0) = 0.06;
uniform float corruption_speed : hint_range(0.0, 10.0) = 2.0;
uniform float corruption_amount : hint_range(0.0, 1.0) = 0.08;


// CRT effects
group_uniforms CRT_Effects;
uniform float scanline_count : hint_range(20.0, 500.0) = 180.0;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.25;
uniform float flicker_strength : hint_range(0.0, 1.0) = 0.04;
uniform float refresh_speed : hint_range(0.0, 2.0) = 0.3;
uniform float refresh_strength : hint_range(0.0, 1.0) = 0.2;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.03;

group_uniforms;


// Generate deterministic random values
float random_value(vec2 p) {
	return fract(
		sin(dot(p, vec2(127.1, 311.7))) * 43758.5453
	);
}


// Generate small pixelated pseudo-characters
float character(vec2 uv, float seed) {
	vec2 pixel = floor(uv * vec2(5.0, 7.0));

	if (
		pixel.x >= 4.0 ||
		pixel.y >= 6.0
	) {
		return 0.0;
	}

	float value = random_value(
		pixel + vec2(seed * 17.0, seed * 31.0)
	);

	return step(0.45, value);
}


void fragment() {
	vec2 uv = UV;

	// Scroll the code down the screen
	vec2 code_uv = uv;
	code_uv.y -= TIME * scroll_speed;

	vec2 grid = code_uv * vec2(columns, rows);
	vec2 cell = floor(grid);
	vec2 local_uv = fract(grid);

	// Random character per cell
	float seed = random_value(cell);

	// Occasionally corrupt individual characters
	float corruption = random_value(
		cell + floor(TIME * corruption_speed)
	);

	if (corruption < corruption_amount) {
		seed = corruption * 100.0;
	}

	// Create variable length lines of code
	float line_length = mix(
		0.35,
		0.98,
		random_value(vec2(cell.y, 12.0))
	);

	float line_mask = step(
		(cell.x + 1.0) / columns,
		line_length
	);

	// Leave occasional spaces between characters
	float space_mask = step(
		0.12,
		random_value(cell + vec2(8.0, 3.0))
	);

	float glyph = character(local_uv, seed);
	glyph *= line_mask * space_mask;

	// Vary character brightness
	glyph *= mix(
		0.4,
		1.0,
		random_value(cell + vec2(4.0, 9.0))
	);

	// Horizontal CRT scanlines
	float scanline = 1.0 - scanline_strength *
		(0.5 + 0.5 * sin(uv.y * scanline_count * TAU));

	// Subtle screen flickering
	float flicker = 1.0 - flicker_strength *
		random_value(vec2(floor(TIME * 20.0), 0.0));

	// Travelling refresh band
	float refresh_position = fract(TIME * refresh_speed);

	float refresh_band = 1.0 - smoothstep(
		0.0,
		0.06,
		abs(uv.y - refresh_position)
	);

	// Background static
	float noise = random_value(
		uv * 500.0 + floor(TIME * 24.0)
	) * noise_strength;

	// Darken the edges of the tube
	vec2 centered_uv = uv * 2.0 - 1.0;

	float vignette = 1.0 - vignette_strength *
		smoothstep(0.4, 1.4, length(centered_uv));

	// Combine the screen effects
	vec3 color = screen_color.rgb * screen_glow;

	color += text_color.rgb * glyph * text_glow;
	color += text_color.rgb * refresh_band * refresh_strength;
	color += text_color.rgb * noise;

	color *= scanline;
	color *= flicker;
	color *= vignette;

	ALBEDO = color;
	EMISSION = color;
}
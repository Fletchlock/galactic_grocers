shader_type spatial;
render_mode unshaded;

// =========================
// Screen Colors
// =========================
group_uniforms Screen;
uniform vec4 background_color : source_color = vec4(0.0, 0.03, 0.015, 1.0);
uniform vec4 grid_color : source_color = vec4(0.08, 0.35, 0.18, 1.0);
uniform vec4 trace_color : source_color = vec4(0.2, 1.0, 0.45, 1.0);
uniform float background_glow : hint_range(0.0, 5.0) = 0.2;
uniform float trace_glow : hint_range(0.0, 10.0) = 3.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.45;

// =========================
// Grid
// =========================
group_uniforms Grid;
uniform float grid_columns : hint_range(2.0, 40.0, 1.0) = 8.0;
uniform float grid_rows : hint_range(2.0, 40.0, 1.0) = 6.0;
uniform float grid_strength : hint_range(0.0, 1.0) = 0.22;
uniform float center_line_strength : hint_range(0.0, 1.0) = 0.35;

// =========================
// Sweep / Trace
// =========================
group_uniforms Trace;
uniform float sweep_speed : hint_range(0.05, 2.0) = 0.35;
uniform float persistence : hint_range(0.01, 1.0) = 0.28;
uniform float line_width : hint_range(0.001, 0.1) = 0.015;
uniform float amplitude : hint_range(0.0, 0.45) = 0.18;
uniform float frequency : hint_range(0.5, 12.0) = 3.0;
uniform float wobble_amount : hint_range(0.0, 0.2) = 0.04;
uniform float wobble_speed : hint_range(0.0, 5.0) = 1.2;
uniform float signal_seed : hint_range(0.0, 100.0) = 0.0;

// =========================
// CRT Effects
// =========================
group_uniforms CRT;
uniform float scanline_count : hint_range(20.0, 500.0) = 160.0;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.12;
uniform float flicker_strength : hint_range(0.0, 1.0) = 0.03;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.025;
uniform float refresh_band_strength : hint_range(0.0, 1.0) = 0.12;
uniform float refresh_band_speed : hint_range(0.0, 2.0) = 0.25;

group_uniforms;

// -------------------------------------
// Helpers
// -------------------------------------
float random_value(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float line_mask(float dist_to_line, float width) {
	return 1.0 - smoothstep(width, width * 1.8, dist_to_line);
}

// Generates the oscilloscope waveform
float waveform(float x, float t) {
	float phase_seed = signal_seed * 1.731;

	float wave1 = sin((x * frequency + t * 1.4) * TAU + phase_seed) * amplitude;
	float wave2 = sin((x * (frequency * 0.47) - t * 0.8) * TAU + phase_seed * 0.7) * amplitude * 0.35;
	float wave3 = sin((x * (frequency * 1.91) + t * 0.35) * TAU + phase_seed * 1.9) * amplitude * 0.15;

	float wobble = sin((x * 2.3 + t * wobble_speed) * TAU + phase_seed * 0.33) * wobble_amount;
	float tiny_noise = (random_value(vec2(floor(x * 80.0), floor(t * 8.0) + signal_seed)) - 0.5) * 0.04;

	return 0.5 + wave1 + wave2 + wave3 + wobble + tiny_noise;
}


void fragment() {
	vec2 uv = UV;
	float t = TIME;

	// Background
	vec3 color = background_color.rgb * background_glow;

	// Grid
	vec2 grid_uv = uv * vec2(grid_columns, grid_rows);
	vec2 grid_frac = abs(fract(grid_uv) - 0.5);

	float vertical_grid = smoothstep(0.46, 0.5, grid_frac.x);
	float horizontal_grid = smoothstep(0.46, 0.5, grid_frac.y);
	float grid = max(vertical_grid, horizontal_grid) * grid_strength;

	float center_h = 1.0 - smoothstep(0.0, 0.008, abs(uv.y - 0.5));
	float center_v = 1.0 - smoothstep(0.0, 0.008, abs(uv.x - 0.5));
	float center_lines = max(center_h, center_v) * center_line_strength;

	color += grid_color.rgb * (grid + center_lines);

	// Sweep logic
	float head_x = fract(t * sweep_speed);

	float trail_age = head_x - uv.x;

	if (trail_age < 0.0) {
		trail_age += 1.0;
	}

	float beam_strength = 1.0 - smoothstep(0.0, persistence, trail_age);

	// Bright sweep head
	float head_glow = 1.0 - smoothstep(0.0, 0.02, abs(uv.x - head_x));

	// Waveform
	float y_signal = waveform(uv.x, t);
	float dist_to_signal = abs(uv.y - y_signal);

	float trace = line_mask(dist_to_signal, line_width);
	float glow_trace = line_mask(dist_to_signal, line_width * 3.0) * 0.45;

	float trace_intensity = trace * beam_strength * 1.15;
	float glow_intensity = glow_trace * beam_strength * 0.65;

	color += trace_color.rgb * trace_glow * (trace_intensity + glow_intensity);
	color += trace_color.rgb * head_glow * trace * 0.35;

	// Occasional interference
	float blip_time = floor(t * 1.2 + signal_seed);
	float blip_x = random_value(vec2(blip_time, signal_seed));
	float blip_y = random_value(vec2(signal_seed, blip_time * 1.37));
	float blip_dist = distance(uv, vec2(blip_x, blip_y));
	float blip = (1.0 - smoothstep(0.0, 0.018, blip_dist)) * 0.25;

	color += trace_color.rgb * blip;

	// CRT scanlines
	float scanline = 1.0 - scanline_strength *
		(0.5 + 0.5 * sin(uv.y * scanline_count * TAU));

	color *= scanline;

	// Screen flickering
	float flicker = 1.0 - flicker_strength *
		random_value(vec2(floor(t * 24.0), 2.0 + signal_seed));

	color *= flicker;

	// Refresh band
	float refresh_pos = fract(t * refresh_band_speed);
	float refresh_band = 1.0 - smoothstep(
		0.0,
		0.08,
		abs(uv.y - refresh_pos)
	);

	color += trace_color.rgb * refresh_band * refresh_band_strength;

	// Background noise
	float noise = (
		random_value(uv * 300.0 + floor(t * 20.0)) - 0.5
	) * noise_strength;

	color += trace_color.rgb * noise;

	// Screen vignette
	vec2 centered_uv = uv * 2.0 - 1.0;

	float vignette = 1.0 - vignette_strength *
		smoothstep(0.35, 1.3, length(centered_uv));

	color *= vignette;
	color = max(color, vec3(0.0));

	ALBEDO = color;
	EMISSION = color;
}
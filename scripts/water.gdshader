shader_type spatial;
render_mode cull_disabled;

// Ocean surface: animated vertex waves, foam on crests, fresnel sky reflection tint.
// game_time and storm are driven from main.gd so the floating docks bob in sync.

uniform vec4 deep_color : source_color = vec4(0.02, 0.2, 0.28, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.1, 0.48, 0.56, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.6, 0.8, 0.9, 1.0);
uniform float game_time = 0.0;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;

varying float wave;
varying float amp;

float wave_h(vec2 p, float t, float a) {
	return (sin(p.x * 0.11 + t * 1.1) * 0.2
		+ sin(p.y * 0.15 + t * 1.4) * 0.16
		+ sin((p.x + p.y) * 0.07 + t * 0.7) * 0.2) * a;
}

void vertex() {
	float a = 1.0 + 1.6 * storm;
	float e = 0.5;
	float h0 = wave_h(VERTEX.xz, game_time, a);
	float hx = wave_h(VERTEX.xz + vec2(e, 0.0), game_time, a);
	float hz = wave_h(VERTEX.xz + vec2(0.0, e), game_time, a);
	VERTEX.y = h0;
	NORMAL = normalize(vec3(h0 - hx, e, h0 - hz));
	wave = h0;
	amp = a;
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	float depth_mix = clamp(wave / amp * 1.6 + 0.5, 0.0, 1.0);
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, depth_mix);

	// foam only on the crests, and mostly in storms
	float foam = clamp(smoothstep(0.4, 0.52, wave / amp) * (0.1 + storm), 0.0, 1.0);
	col = mix(col, vec3(0.9, 0.95, 0.97), foam * 0.8);

	ALBEDO = col;
	ROUGHNESS = mix(0.18, 0.45, foam);
	METALLIC = 0.0;
	SPECULAR = 0.35;
	EMISSION = fres * sky_tint.rgb * (0.06 + 0.2 * daylight);
}

shader_type spatial;
render_mode cull_disabled;

// Ocean: big swell (same formula as main.gd wave_h so the docks bob in sync),
// two scrolling detail normal maps for the small chop, sky reflection by fresnel,
// a sharp sun glint, crest foam and broken foam rings around the platform legs.

uniform vec4 deep_color : source_color = vec4(0.004, 0.06, 0.11, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.02, 0.27, 0.33, 1.0);
uniform vec4 sky_tint : source_color = vec4(0.6, 0.8, 0.9, 1.0);
uniform vec4 sky_top : source_color = vec4(0.17, 0.41, 0.74, 1.0);
uniform vec3 sun_dir = vec3(0.3, 0.7, 0.3);
uniform vec4 sun_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float game_time = 0.0;
uniform float storm : hint_range(0.0, 1.0) = 0.0;
uniform float daylight : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D nmap_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D nmap_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 legs = vec4(-5.2, 0.0, 5.2, 0.0);   // xz of the two concrete legs
uniform float leg_r = 2.6;

varying float wave;
varying float amp;
varying vec3 wpos;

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
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = game_time;
	vec2 p = wpos.xz;
	float chop = 1.0 + 1.5 * storm;

	// small chop: two normal maps scrolling in different directions and scales
	vec3 na = texture(nmap_a, p * 0.035 + vec2(t * 0.011, t * 0.006)).rgb;
	vec3 nb = texture(nmap_b, p * 0.09 + vec2(-t * 0.009, t * 0.014)).rgb;
	vec3 nc = texture(nmap_a, p * 0.21 + vec2(t * 0.02, -t * 0.017)).rgb;
	vec3 nm = normalize((na + nb + nc * 0.7) / 2.7 * 2.0 - 1.0);
	nm.xy *= chop;
	NORMAL_MAP = normalize(nm) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;

	// perturbed normal in view space for our own fresnel / glint
	vec3 n = normalize(NORMAL + (VIEW_MATRIX * vec4(nm.x, 0.0, nm.y, 0.0)).xyz * 0.35 * chop);
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = 0.03 + 0.97 * pow(1.0 - ndv, 5.0);

	// body colour: deeper in troughs, lighter green-blue through the crests
	float crest = clamp(wave / amp * 1.4 + 0.5, 0.0, 1.0);
	vec3 body = mix(deep_color.rgb, shallow_color.rgb, crest * 0.8);
	body *= 0.35 + 0.65 * daylight;

	// reflected sky: horizon near grazing angles, sky top when looking down
	vec3 sky = mix(sky_top.rgb, sky_tint.rgb, pow(1.0 - ndv, 2.0));

	// sun glint along the reflected direction
	vec3 l = normalize((VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz);
	vec3 h = normalize(l + v);
	float spec = pow(clamp(dot(n, h), 0.0, 1.0), 900.0) * 6.0 + pow(clamp(dot(n, h), 0.0, 1.0), 120.0) * 0.35;
	spec *= daylight * (1.0 - 0.8 * storm);

	// foam: wind-blown crests (more in storms) and rings where the sea hits the legs
	float fn = texture(foam_noise, p * 0.06 + vec2(t * 0.01, 0.0)).r;
	float fn2 = texture(foam_noise, p * 0.17 - vec2(0.0, t * 0.02)).r;
	float crest_foam = smoothstep(0.45, 0.62, wave / amp + (fn - 0.5) * 0.5) * (0.15 + 0.85 * storm);
	float d = min(distance(p, legs.xy), distance(p, legs.zw)) - leg_r;
	float ring = smoothstep(1.8, 0.0, d) * smoothstep(0.25, 0.65, fn2 + 0.25 * sin(t * 1.7 + d * 3.0));
	float foam = clamp(crest_foam * smoothstep(0.35, 0.7, fn2) + ring, 0.0, 1.0);

	vec3 col = mix(body, sky * (0.25 + 0.75 * daylight), fres);
	col = mix(col, vec3(0.92, 0.95, 0.96) * (0.3 + 0.7 * daylight), foam * 0.85);

	ALBEDO = col * 0.35;
	EMISSION = col * 0.65 + spec * sun_color.rgb;
	ROUGHNESS = mix(0.08, 0.6, foam);
	METALLIC = 0.0;
	SPECULAR = 0.35;
}

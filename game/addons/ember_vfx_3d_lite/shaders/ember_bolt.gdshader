shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// Lightning bolt / energy beam along the quad's Y axis. A new random shape every few frames.
// Use a tall quad (for example 0.8 x 4). base_angle turns it, so a bolt can be a horizontal arc.
#include "ember_common.gdshaderinc"

uniform vec4 glow_color : source_color = vec4(0.45, 0.6, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float brightness : hint_range(0.0, 8.0) = 1.8;
uniform float amplitude : hint_range(0.0, 1.5) = 0.55;
uniform float jag_frequency : hint_range(1.0, 24.0) = 6.0;
uniform float core_width : hint_range(0.002, 0.2) = 0.02;
uniform float glow_width : hint_range(0.01, 0.8) = 0.2;
uniform float branches : hint_range(0.0, 1.0) = 0.6;
uniform float flicker_rate : hint_range(1.0, 60.0) = 22.0;
uniform float pin_ends : hint_range(0.0, 1.0) = 1.0;
uniform float base_angle = 0.0;
uniform float fade_in : hint_range(0.0, 1.0) = 0.0;
uniform float fade_out : hint_range(0.0, 1.0) = 0.5;
uniform int billboard_mode : hint_enum("Camera", "Upright", "Ground", "Stretch", "Along X") = 0;

varying float v_seed;
varying float v_life;
varying float v_view_z;

void vertex() {
	v_seed = fract(INSTANCE_CUSTOM.x * 0.15915494);
	v_life = INSTANCE_CUSTOM.y;
	float ang = base_angle;
	MODELVIEW_MATRIX = VIEW_MATRIX * ember_particle_matrix(MODEL_MATRIX, INV_VIEW_MATRIX, billboard_mode, ang, 1.0, vec3(0.0));
	v_view_z = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

float bolt_path(float h, float seed, float amp) {
	float f = jag_frequency;
	float v = (ember_noise(vec2(h * f, seed)) - 0.5) * 1.0;
	v += (ember_noise(vec2(h * f * 2.3 + 9.0, seed + 3.7)) - 0.5) * 0.5;
	v += (ember_noise(vec2(h * f * 5.1 + 19.0, seed + 8.1)) - 0.5) * 0.22;
	float pin = mix(1.0, sin(clamp(h, 0.0, 1.0) * 3.14159), pin_ends);
	return v * amp * pin * 1.6;
}

void fragment() {
	float h = 1.0 - UV.y;
	float x = (UV.x * 2.0 - 1.0);
	float step_t = floor(TIME * flicker_rate + v_seed * 31.0);
	float seed = v_seed * 53.0 + step_t * 7.31;
	float c0 = bolt_path(h, seed, amplitude);
	float d0 = abs(x - c0);
	float core = exp(-pow(d0 / core_width, 2.0) * 0.5);
	float glow = exp(-d0 / glow_width) * 0.55;
	// One side branch that leaves the main bolt part-way up.
	float bh = 0.35 + 0.3 * ember_hash11(seed);
	float side = ember_hash11(seed + 1.0) > 0.5 ? 1.0 : -1.0;
	float t = max(h - bh, 0.0);
	float c1 = bolt_path(h + 3.0, seed + 5.0, amplitude * 0.6) * 0.5 + bolt_path(bh, seed, amplitude) + side * t * 0.9;
	float d1 = abs(x - c1);
	float on = step(bh, h) * (1.0 - smoothstep(0.0, 0.45, t)) * branches;
	core += exp(-pow(d1 / (core_width * 0.9), 2.0) * 0.5) * on * 0.7;
	glow += exp(-d1 / (glow_width * 0.7)) * on * 0.25;
	// Whole-bolt flicker: some frames dim.
	float fl = 0.55 + 0.45 * ember_hash11(step_t + v_seed * 13.0);
	float env = ember_envelope(v_life, fade_in, fade_out) * fl;
	vec3 col = glow_color.rgb * glow + core_color.rgb * core * 1.2;
	float edge = (1.0 - smoothstep(0.85, 1.0, abs(x))) * smoothstep(0.0, 0.03, h) * (1.0 - smoothstep(0.97, 1.0, h));
	float a = clamp(max(core, glow), 0.0, 1.0) * edge;
	ALBEDO = ember_tint(col * COLOR.rgb) * brightness * intensity;
	ALPHA = clamp(a * COLOR.a * env * tint.a * ember_cam_fade(v_view_z, camera_fade), 0.0, 1.0);
}

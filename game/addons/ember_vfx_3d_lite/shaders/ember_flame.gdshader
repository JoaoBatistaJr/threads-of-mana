shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// Flipbook-free flame tongue: a tapered flame whose shape and heat colour come from
// scrolling noise. Use on a tall quad (about 1 x 1.6) that rises over its lifetime.
#include "ember_common.gdshaderinc"

uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform float brightness : hint_range(0.0, 8.0) = 1.4;
uniform float rise_speed : hint_range(0.0, 8.0) = 2.4;
uniform float noise_scale : hint_range(0.5, 8.0) = 2.4;
uniform float sway : hint_range(0.0, 1.5) = 0.35;
uniform float taper : hint_range(0.2, 2.0) = 0.8;
uniform float tongue_cut : hint_range(0.0, 1.0) = 0.55;
uniform float base_width : hint_range(0.2, 1.0) = 0.75;
uniform float fade_in : hint_range(0.0, 1.0) = 0.12;
uniform float fade_out : hint_range(0.0, 1.0) = 0.45;
uniform int billboard_mode : hint_enum("Camera", "Upright") = 1;

varying float v_seed;
varying float v_life;
varying float v_view_z;

void vertex() {
	v_seed = fract(INSTANCE_CUSTOM.x * 0.15915494);
	v_life = INSTANCE_CUSTOM.y;
	MODELVIEW_MATRIX = VIEW_MATRIX * ember_particle_matrix(MODEL_MATRIX, INV_VIEW_MATRIX, billboard_mode, 0.0, 1.0, vec3(0.0));
	v_view_z = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	float h = 1.0 - UV.y;                 // 0 at the base, 1 at the tip
	float x = UV.x * 2.0 - 1.0;
	float t = TIME * rise_speed;
	float sd = v_seed * 37.0;
	// Sideways wobble grows toward the tip.
	float wob = (ember_noise(vec2(h * 2.2 - t * 0.35, sd)) - 0.5) * 2.0 * sway * h;
	float xw = x - wob;
	float width = pow(max(1.0 - h, 0.0), taper) * base_width;
	width *= smoothstep(0.0, 0.14, h) * 0.75 + 0.25;
	// Noise rising up the flame carves it into tongues.
	float n = ember_fbm(vec2(x * noise_scale * 0.7 + sd, h * noise_scale - t));
	float body = 1.0 - abs(xw) / max(width, 0.001);
	float dens = body + (n - 0.5) * tongue_cut * 1.8 - h * 0.25;
	float a = smoothstep(0.0, 0.3, dens);
	a *= smoothstep(0.0, 0.06, h);
	float heat = clamp(dens * 0.62 + (1.0 - h) * 0.22 - v_life * 0.3, 0.0, 1.0);
	vec3 col = texture(ramp, vec2(heat, 0.5)).rgb * COLOR.rgb;
	float env = ember_envelope(v_life, fade_in, fade_out);
	ALBEDO = ember_tint(col) * brightness * intensity;
	ALPHA = clamp(a * COLOR.a * env * tint.a * ember_cam_fade(v_view_z, camera_fade), 0.0, 1.0);
}

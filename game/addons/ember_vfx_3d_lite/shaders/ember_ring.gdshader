shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// Expanding ring: shockwaves, ground rings, nova rings, impact rings.
// Let the particle scale grow over its life (scale curve) to make the ring travel outward.
#include "ember_common.gdshaderinc"

uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform float brightness : hint_range(0.0, 8.0) = 1.6;
uniform float ring_radius : hint_range(0.3, 0.95) = 0.8;
uniform float ring_width : hint_range(0.01, 0.5) = 0.14;
uniform float thin_over_life : hint_range(0.0, 1.0) = 0.7;
uniform float trail : hint_range(0.0, 4.0) = 2.5;
uniform float breakup : hint_range(0.0, 1.0) = 0.5;
uniform float breakup_scale : hint_range(1.0, 24.0) = 7.0;
uniform float fill : hint_range(0.0, 1.0) = 0.0;
uniform float fade_in : hint_range(0.0, 1.0) = 0.03;
uniform float fade_out : hint_range(0.0, 1.0) = 0.6;
uniform float spin : hint_range(-4.0, 4.0) = 0.0;
uniform int billboard_mode : hint_enum("Camera", "Upright", "Ground") = 2;

varying float v_seed;
varying float v_life;
varying float v_view_z;

void vertex() {
	v_seed = fract(INSTANCE_CUSTOM.x * 0.15915494);
	v_life = INSTANCE_CUSTOM.y;
	float ang = INSTANCE_CUSTOM.x + spin * v_life * EMBER_TAU;
	MODELVIEW_MATRIX = VIEW_MATRIX * ember_particle_matrix(MODEL_MATRIX, INV_VIEW_MATRIX, billboard_mode, ang, 1.0, vec3(0.0));
	v_view_z = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float life = v_life;
	float ang = atan(p.y, p.x);
	// Noise on a circle (cos/sin) so the seam at +-PI is invisible.
	float br = ember_noise(vec2(cos(ang), sin(ang)) * breakup_scale * 0.5 + vec2(v_seed * 20.0, life * 2.0));
	br = mix(1.0, 0.35 + br * 1.1, breakup);
	float w = ring_width * (1.0 - thin_over_life * life) * (0.6 + 0.4 * br);
	float d = r - ring_radius;
	float front = 1.0 - smoothstep(0.0, w * 0.6, d);
	float back = exp(-max(-d, 0.0) / max(w, 0.001) * trail * 0.6);
	float a = front * back * br;
	a += fill * (1.0 - smoothstep(0.0, ring_radius, r)) * 0.4;
	a *= 1.0 - smoothstep(0.9, 1.0, r);
	float heat = clamp(a * 0.9 + (1.0 - life) * 0.3, 0.0, 1.0);
	vec3 col = texture(ramp, vec2(heat, 0.5)).rgb * COLOR.rgb;
	float env = ember_envelope(life, fade_in, fade_out);
	ALBEDO = ember_tint(col) * brightness * intensity;
	ALPHA = clamp(a * COLOR.a * env * tint.a * ember_cam_fade(v_view_z, camera_fade), 0.0, 1.0);
}

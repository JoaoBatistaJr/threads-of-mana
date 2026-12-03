shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
// Glow sprite: soft core, halo, optional 4-point star, twinkle, wobble and orbit.
// Also the spark shader: set billboard_mode to Stretch and the sprite becomes a streak with a hot head.
#include "ember_common.gdshaderinc"

uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform float ramp_mix : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.0, 8.0) = 1.5;
uniform float core_size : hint_range(0.02, 1.0) = 0.18;
uniform float halo : hint_range(0.0, 2.0) = 0.6;
uniform float halo_falloff : hint_range(0.5, 12.0) = 3.5;
uniform float star : hint_range(0.0, 1.0) = 0.0;
uniform float star_sharp : hint_range(4.0, 60.0) = 22.0;
uniform float twinkle : hint_range(0.0, 1.0) = 0.0;
uniform float twinkle_speed : hint_range(0.0, 30.0) = 8.0;
uniform float tail : hint_range(0.0, 1.0) = 0.0;
uniform float wobble : hint_range(0.0, 3.0) = 0.0;
uniform float wobble_speed : hint_range(0.0, 6.0) = 1.0;
uniform float orbit_radius : hint_range(0.0, 5.0) = 0.0;
uniform float orbit_speed : hint_range(-12.0, 12.0) = 2.0;
uniform float orbit_tilt : hint_range(0.0, 1.0) = 0.35;
uniform float spin : hint_range(-4.0, 4.0) = 0.0;
uniform float fade_in : hint_range(0.0, 1.0) = 0.15;
uniform float fade_out : hint_range(0.0, 1.0) = 0.4;
uniform int billboard_mode : hint_enum("Camera", "Upright", "Ground", "Stretch") = 0;
uniform float stretch : hint_range(1.0, 30.0) = 1.0;

varying float v_seed;
varying float v_life;
varying float v_view_z;

void vertex() {
	v_seed = fract(INSTANCE_CUSTOM.x * 0.15915494);
	v_life = INSTANCE_CUSTOM.y;
	float ang = INSTANCE_CUSTOM.x + spin * v_life * EMBER_TAU;
	vec3 off = vec3(0.0);
	if (wobble > 0.0) {
		float t = TIME * wobble_speed;
		float s = v_seed * 100.0;
		off += wobble * vec3(sin(t * 1.3 + s), sin(t * 0.9 + s * 1.7) * 0.6, cos(t * 1.1 + s * 0.7));
	}
	if (orbit_radius > 0.0) {
		float a = v_seed * EMBER_TAU + TIME * orbit_speed * (0.75 + 0.5 * fract(v_seed * 7.0));
		vec3 o = vec3(cos(a), 0.0, sin(a)) * orbit_radius;
		float tilt = (fract(v_seed * 13.0) - 0.5) * 2.0 * orbit_tilt * 3.14159;
		o = vec3(o.x, o.y * cos(tilt) - o.z * sin(tilt), o.y * sin(tilt) + o.z * cos(tilt));
		off += o;
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * ember_particle_matrix(MODEL_MATRIX, INV_VIEW_MATRIX, billboard_mode, ang, stretch, off);
	v_view_z = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = exp(-pow(r / core_size, 2.0));
	float hl = exp(-r * halo_falloff) * halo;
	float st = 0.0;
	if (star > 0.0) {
		st = (exp(-abs(p.x) * star_sharp) * (1.0 - smoothstep(0.0, 1.0, abs(p.y))) +
			exp(-abs(p.y) * star_sharp) * (1.0 - smoothstep(0.0, 1.0, abs(p.x)))) * star;
	}
	float a = core + hl + st;
	if (tail > 0.0) {
		a *= mix(1.0, smoothstep(-1.0, 0.9, p.y), tail);
	}
	a *= 1.0 - smoothstep(0.8, 1.0, r);
	float tw = 1.0;
	if (twinkle > 0.0) {
		tw = 1.0 - twinkle + twinkle * (0.5 + 0.5 * sin(TIME * twinkle_speed + v_seed * 60.0));
	}
	vec3 col = COLOR.rgb;
	if (ramp_mix > 0.0) {
		col = mix(col, texture(ramp, vec2(clamp(a * 0.7, 0.0, 1.0), 0.5)).rgb * COLOR.rgb, ramp_mix);
	}
	col = mix(col, vec3(1.0), clamp(core * 0.5, 0.0, 1.0));
	float env = ember_envelope(v_life, fade_in, fade_out) * tw;
	ALBEDO = ember_tint(col) * brightness * intensity;
	float gfade = billboard_mode == 2 ? 1.0 : ember_ground_alpha((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y);
	ALPHA = clamp(a * COLOR.a * env * tint.a * ember_cam_fade(v_view_z, camera_fade) * gfade, 0.0, 1.0);
}

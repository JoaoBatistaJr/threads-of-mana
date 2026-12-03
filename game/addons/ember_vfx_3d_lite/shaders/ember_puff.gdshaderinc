// Soft billboard puff with noise erosion. Used by ember_puff_add (fire, glows, magic)
// and ember_puff_mix (smoke, dust, steam, poison). Pure shader math, no textures needed.
#include "ember_common.gdshaderinc"

group_uniforms look;
uniform sampler2D ramp : source_color, filter_linear, repeat_disable;
uniform float ramp_mix : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.0, 8.0) = 1.0;
uniform float core_heat : hint_range(0.0, 2.0) = 0.0;
uniform float heat_decay : hint_range(0.0, 2.0) = 0.6;
uniform float shade : hint_range(0.0, 2.0) = 0.0;
uniform vec2 light_dir = vec2(0.5, 0.85);
group_uniforms shape;
uniform float noise_scale : hint_range(0.2, 8.0) = 2.2;
uniform float noise_strength : hint_range(0.0, 2.0) = 0.9;
uniform float erode : hint_range(0.0, 2.0) = 0.8;
uniform float softness : hint_range(0.02, 1.0) = 0.35;
uniform float falloff : hint_range(0.0, 4.0) = 0.0;
uniform float flow : hint_range(0.0, 4.0) = 0.5;
group_uniforms motion;
uniform float spin : hint_range(-4.0, 4.0) = 0.0;
uniform float fade_in : hint_range(0.0, 1.0) = 0.1;
uniform float fade_out : hint_range(0.0, 1.0) = 0.5;
uniform int billboard_mode : hint_enum("Camera", "Upright", "Ground", "Stretch") = 0;
uniform float stretch : hint_range(1.0, 20.0) = 1.0;

varying float v_seed;
varying float v_life;
varying float v_view_z;

void vertex() {
	v_seed = fract(INSTANCE_CUSTOM.x * 0.15915494);
	v_life = INSTANCE_CUSTOM.y;
	float ang = INSTANCE_CUSTOM.x + spin * v_life * EMBER_TAU * (v_seed - 0.3);
	MODELVIEW_MATRIX = VIEW_MATRIX * ember_particle_matrix(MODEL_MATRIX, INV_VIEW_MATRIX, billboard_mode, ang, stretch, vec3(0.0));
	v_view_z = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float life = v_life;
	vec2 q = p * noise_scale + vec2(v_seed * 41.7, v_seed * 17.3) + vec2(0.35, -1.0) * life * flow;
	vec2 w = vec2(ember_noise(q * 1.3 + 3.0), ember_noise(q * 1.3 + 7.0)) - 0.5;
	float n = ember_fbm(q + w * 1.4);
	float dens = (1.0 - r) + (n - 0.5) * noise_strength - erode * life;
	float a = smoothstep(0.0, softness, dens);
	a *= 1.0 - smoothstep(0.78, 1.0, r);
	if (falloff > 0.0) {
		a *= pow(clamp(1.0 - r, 0.0, 1.0), falloff);
	}
	float heat = clamp(dens * 0.9 + core_heat * (1.0 - r) - life * heat_decay, 0.0, 1.0);
	vec3 rc = texture(ramp, vec2(heat, 0.5)).rgb;
	vec3 col = mix(COLOR.rgb, rc * COLOR.rgb, ramp_mix);
	if (shade > 0.0) {
		col *= max(0.2, 1.0 + shade * (dot(p, normalize(light_dir)) * 0.6 + (n - 0.5) * 0.8));
	}
	float env = ember_envelope(life, fade_in, fade_out);
	float al = a * COLOR.a * env * tint.a * ember_cam_fade(v_view_z, camera_fade);
	al *= ember_ground_alpha((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y);
	vec3 c = ember_tint(col) * brightness;
#ifdef EMBER_ADDITIVE
	ALBEDO = c * intensity;
	ALPHA = clamp(al, 0.0, 1.0);
#else
	ALBEDO = c;
	ALPHA = clamp(al * intensity, 0.0, 1.0);
#endif
}

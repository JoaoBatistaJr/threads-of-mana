// Ember VFX 3D - shared helpers. Keep this file next to the shaders.
// Everything is plain math: no textures, no depth buffer, no screen reads.

uniform vec4 tint : source_color = vec4(1.0);
uniform float intensity : hint_range(0.0, 4.0) = 1.0;
uniform float camera_fade : hint_range(0.0, 5.0) = 0.6;
// Set by EmberFX: world height of the effect origin. Sprites that use ground fading dissolve below it.
uniform float ground_y = -10000.0;
uniform float ground_fade : hint_range(0.0, 3.0) = 0.8;

const float EMBER_TAU = 6.2831853;

float ember_hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float ember_hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 ember_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float ember_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = ember_hash21(i);
	float b = ember_hash21(i + vec2(1.0, 0.0));
	float c = ember_hash21(i + vec2(0.0, 1.0));
	float d = ember_hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Three octaves, range roughly 0..1.
float ember_fbm(vec2 p) {
	float v = 0.5 * ember_noise(p);
	p = p * 2.03 + vec2(11.7, 5.3);
	v += 0.25 * ember_noise(p);
	p = p * 2.01 + vec2(3.1, 17.9);
	v += 0.125 * ember_noise(p);
	return v / 0.875;
}

vec3 ember_rotate_axis(vec3 v, vec3 axis, float ang) {
	float c = cos(ang);
	float s = sin(ang);
	return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

// Particle orientation. mode: 0 faces the camera, 1 faces the camera but stays upright,
// 2 lies flat on the ground, 3 stretches along the particle velocity (needs "Align Y" in
// the particle material), 4 runs along the node X axis and faces the camera (arcs and beams). Keeps the scale of the particle / node transform.
mat4 ember_particle_matrix(mat4 model, mat4 inv_view, int mode, float angle, float stretch, vec3 offset) {
	vec3 pos = model[3].xyz + offset;
	if (mode == 2) {
		pos.y += 0.03; // keeps ground-flat sprites from z-fighting with the floor
	}
	vec3 sc = vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
	vec3 back = normalize(inv_view[2].xyz);
	vec3 x;
	vec3 y;
	vec3 z;
	if (mode == 0) {
		vec3 r = normalize(inv_view[0].xyz);
		vec3 u = normalize(inv_view[1].xyz);
		float c = cos(angle);
		float s = sin(angle);
		x = r * c + u * s;
		y = -r * s + u * c;
		z = back;
	} else if (mode == 1) {
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 rr = cross(up, back);
		if (dot(rr, rr) < 0.0001) {
			rr = inv_view[0].xyz;
		}
		x = normalize(rr);
		y = up;
		z = cross(x, y);
	} else if (mode == 2) {
		float c = cos(angle);
		float s = sin(angle);
		x = vec3(c, 0.0, s);
		y = vec3(s, 0.0, -c);
		z = vec3(0.0, 1.0, 0.0);
	} else {
		vec3 v = normalize(mode == 4 ? model[0].xyz : model[1].xyz);
		vec3 rr = cross(v, back);
		if (dot(rr, rr) < 0.0001) {
			rr = inv_view[0].xyz;
		}
		x = normalize(rr);
		y = v;
		z = cross(x, y);
		sc.y *= stretch;
	}
	return mat4(vec4(x * sc.x, 0.0), vec4(y * sc.y, 0.0), vec4(z * sc.z, 0.0), vec4(pos, 1.0));
}

float ember_envelope(float life, float fade_in, float fade_out) {
	float a = fade_in > 0.0001 ? smoothstep(0.0, fade_in, life) : 1.0;
	float b = fade_out > 0.0001 ? 1.0 - smoothstep(1.0 - fade_out, 1.0, life) : 1.0;
	return a * b;
}

float ember_cam_fade(float view_z, float amount) {
	return amount > 0.0001 ? smoothstep(amount * 0.3, amount, -view_z) : 1.0;
}

float ember_ground_alpha(float world_y) {
	return ground_y < -9999.0 ? 1.0 : smoothstep(ground_y, ground_y + ground_fade, world_y);
}

// Applies the tint. White leaves colours alone, grey dims them, and a coloured tint
// recolours the effect (the brightness pattern is kept, the hue becomes the tint).
vec3 ember_tint(vec3 c) {
	float v = max(max(tint.r, tint.g), tint.b);
	vec3 hue = tint.rgb / max(v, 0.0001);
	float s = 1.0 - min(min(hue.r, hue.g), hue.b);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 recolour = hue * l * 1.6;
	return mix(c, recolour, clamp(s * 1.25, 0.0, 1.0)) * v;
}

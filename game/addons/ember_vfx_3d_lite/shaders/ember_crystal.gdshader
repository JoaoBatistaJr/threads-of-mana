shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_opaque, cull_back;
// Faceted shard / debris shader for mesh particles (ice shards, rocks, glass).
// Flat facets are worked out from screen derivatives, so any mesh looks cut. Tumbles by itself.
#include "ember_common.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform vec4 rim_color : source_color = vec4(0.85, 0.97, 1.0, 1.0);
uniform vec3 light_direction = vec3(0.4, 0.8, 0.45);
uniform float ambient : hint_range(0.0, 1.0) = 0.4;
uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
uniform float shine : hint_range(0.0, 4.0) = 1.4;
uniform float shine_power : hint_range(2.0, 128.0) = 28.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.9;
uniform float glow : hint_range(0.0, 2.0) = 0.15;
uniform float tumble : hint_range(0.0, 20.0) = 4.0;
uniform float fade_out : hint_range(0.0, 1.0) = 0.25;

varying float v_seed;
varying float v_life;

void vertex() {
	v_seed = fract(INSTANCE_CUSTOM.x * 0.15915494);
	v_life = INSTANCE_CUSTOM.y;
	vec3 axis = normalize(vec3(ember_hash11(v_seed * 91.0) - 0.5, ember_hash11(v_seed * 57.0) - 0.5, ember_hash11(v_seed * 23.0) - 0.5) + vec3(0.001));
	float ang = v_seed * EMBER_TAU + v_life * tumble * (0.4 + v_seed);
	VERTEX = ember_rotate_axis(VERTEX, axis, ang);
	NORMAL = ember_rotate_axis(NORMAL, axis, ang);
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 v = normalize(-VERTEX);
	n = dot(n, v) < 0.0 ? -n : n;
	vec3 l = normalize((VIEW_MATRIX * vec4(normalize(light_direction), 0.0)).xyz);
	float diff = max(dot(n, l), 0.0);
	float rim = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), rim_power);
	float spec = pow(max(dot(reflect(-l, n), v), 0.0), shine_power) * shine;
	// A little per-facet variation so neighbouring faces read as separate planes.
	float facet = 0.9 + 0.2 * ember_hash21(floor(n.xy * 6.0 + n.z * 3.0 + v_seed * 10.0));
	vec3 col = COLOR.rgb * base_color.rgb * (ambient + (1.0 - ambient) * diff) * facet;
	col += rim_color.rgb * rim * 0.6 + vec3(spec);
	col += base_color.rgb * glow;
	float fade = 1.0 - smoothstep(1.0 - fade_out, 1.0, v_life);
	ALBEDO = ember_tint(col) * intensity;
	ALPHA = clamp(opacity * COLOR.a * fade * tint.a, 0.0, 1.0);
}

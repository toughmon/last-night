// Shared by every creature: white hit flash, a tint for frozen / poisoned
// states, and an ash-like dissolve used on death.
// Values per creature come from a table that holds only 256 of them, so the
// hero, who is made of many parts, brings its own material instead (SINGLE).
#ifdef SINGLE
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
#else
instance uniform float flash : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
#endif
uniform float lift = 0.0; // raises everyone above the floor in the darkest chapters

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// `at` is in texture pixels, so that single pictures and strips burn alike.
vec4 actor(vec4 c, vec2 at) {
	c.rgb = c.rgb * (1.0 + lift) + lift * 0.035;
	float grey = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	c.rgb = mix(c.rgb, tint.rgb * (0.35 + grey * 1.3), tint.a);
	c.rgb = mix(c.rgb, vec3(1.0, 0.96, 0.9), flash);
	if (dissolve > 0.0) {
		float n = noise(at / 15.0) * 0.7 + noise(at / 5.6) * 0.3;
		float edge = dissolve * 1.15 - n;
		c.a *= 1.0 - smoothstep(0.0, 0.06, edge);
		c.rgb = mix(c.rgb, vec3(0.75, 0.32, 0.16), smoothstep(-0.10, 0.0, edge) * 0.8);
	}
	return c;
}

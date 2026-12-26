shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.6);
uniform float hurt = 0.0;
uniform float fog = 0.0;
uniform vec4 fog_color : source_color = vec4(0.8, 0.8, 0.82, 1.0);
uniform vec2 scroll = vec2(0.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 d = (UV - 0.5) * vec2(1.5, 1.35);
	float v = smoothstep(0.42, 1.0, length(d));
	vec4 c = vec4(tint.rgb, tint.a * v);
	if (fog > 0.0) {
		vec2 p = (UV + scroll) * vec2(2.2, 3.4);
		float n = noise(p + TIME * vec2(0.05, 0.02)) * 0.6 + noise(p * 2.3 - TIME * vec2(0.04, 0.03)) * 0.4;
		float a = smoothstep(0.45, 0.95, n) * fog;
		c = vec4(mix(c.rgb, fog_color.rgb, a / max(a + c.a, 0.001)), a + c.a * (1.0 - a));
	}
	c.rgb = mix(c.rgb, vec3(0.45, 0.02, 0.02), hurt * v);
	c.a = max(c.a, hurt * v * 0.75);
	COLOR = c;
}

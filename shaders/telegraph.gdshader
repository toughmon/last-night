shader_type canvas_item;
// Attack warning: the whole area shows dimly, then fills up as the blow nears.
// mode 0 fills from the centre outwards, mode 1 from the bottom edge upwards.
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform float mode = 0.0;
instance uniform float fade = 1.0;

void fragment() {
	vec4 c = COLOR;
	float d = mode < 0.5 ? length(UV - 0.5) * 2.0 : 1.0 - UV.y;
	float reach = progress * 1.02;
	float filled = 1.0 - smoothstep(reach - 0.03, reach, d);
	float line = smoothstep(reach - 0.05, reach - 0.01, d) * filled;
	float base = 0.34 + 0.12 * sin(TIME * 9.0);
	c.a *= mix(base, 0.88, filled) * fade;
	c.rgb += vec3(0.35, 0.16, 0.10) * line;
	COLOR = c;
}

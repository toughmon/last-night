shader_type canvas_item;
// Attack warning: the whole area shows dimly, then fills up as the blow nears.
// Each warning brings its values in its self_modulate (see Telegraphs, and
// actor.gdshader for why): r progress, g mode, b fade.
// mode 0 fills from the centre outwards, mode 1 from the bottom edge upwards.
varying flat vec4 self;

void vertex() {
	self = COLOR;
	COLOR = vec4(1.0);
}

void fragment() {
	vec4 c = COLOR;
	float d = self.g < 0.5 ? length(UV - 0.5) * 2.0 : 1.0 - UV.y;
	float reach = self.r * 1.02;
	float filled = 1.0 - smoothstep(reach - 0.03, reach, d);
	float line = smoothstep(reach - 0.05, reach - 0.01, d) * filled;
	float base = 0.34 + 0.12 * sin(TIME * 9.0);
	c.a *= mix(base, 0.88, filled) * self.b;
	c.rgb += vec3(0.35, 0.16, 0.10) * line;
	COLOR = c;
}

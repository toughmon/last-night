shader_type canvas_item;
// What sets one creature apart from the next travels in its self_modulate
// (see Enemy): r flash, g dissolve, b 1 slowed / 2 frozen, a phase of the cloth.
// Never use `instance uniform` for this: the Compatibility renderer declares
// room for 16 users only, and phones draw garbage from the 17th on.
#include "actor.gdshaderinc"

const vec4 SLOWED = vec4(0.62, 0.78, 0.95, 0.28);
const vec4 FROZEN = vec4(0.55, 0.68, 0.85, 0.55);
const float RIPPLE = 3.4; // strength in texture pixels; painted poses only

varying flat vec4 self;

void vertex() {
	self = COLOR;
	COLOR = vec4(1.0);
}

void fragment() {
	vec2 uv = UV;
	if (self.a > 0.0) {
		// a held pose still breathes: hems and wing tips drift, the chest does not
		float loose = smoothstep(0.10, 0.62, length((UV - vec2(0.5, 0.42)) * vec2(1.0, 0.85)));
		uv += vec2(sin(UV.y * 10.0 - self.a + UV.x * 4.0), 0.6 * sin(UV.x * 9.0 - self.a * 0.8)) * loose * RIPPLE * TEXTURE_PIXEL_SIZE;
	}
	vec4 tint = self.b > 1.5 ? FROZEN : (self.b > 0.5 ? SLOWED : vec4(0.0));
	COLOR = actor(texture(TEXTURE, uv), UV / TEXTURE_PIXEL_SIZE, self.r, tint, self.g);
}

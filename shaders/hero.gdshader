shader_type canvas_item;
// The hero: like any actor, plus cloth that ripples towards the hem.
#define SINGLE
#include "actor.gdshaderinc"
uniform vec2 cloth = vec2(0.0); // x: phase, y: strength in texture pixels

varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	// shoulders and head stay still, the torn edges move the most
	float loose = smoothstep(0.30, 1.0, UV.y);
	vec2 wave = vec2(sin(UV.y * 11.0 - cloth.x + UV.x * 3.0), 0.45 * sin(UV.x * 9.0 - cloth.x * 0.8));
	vec2 uv = UV + wave * loose * cloth.y * TEXTURE_PIXEL_SIZE;
	COLOR = actor(texture(TEXTURE, uv) * ink, UV / TEXTURE_PIXEL_SIZE);
}

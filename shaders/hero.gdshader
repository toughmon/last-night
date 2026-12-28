shader_type canvas_item;
// The hero and what belongs to them: like any creature, plus cloth that ripples
// towards the hem. Shared by a few parts, so plain uniforms do.
#include "actor.gdshaderinc"
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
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
	COLOR = actor(texture(TEXTURE, uv) * ink, UV / TEXTURE_PIXEL_SIZE, flash, tint, 0.0);
}

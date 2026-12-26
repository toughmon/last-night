shader_type canvas_item;
#include "actor.gdshaderinc"
instance uniform vec2 cloth = vec2(0.0); // x: phase, y: strength in texture pixels; painted poses only

varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec2 uv = UV;
	if (cloth.y > 0.0) {
		// a held pose still breathes: hems and wing tips drift, the chest does not
		float loose = smoothstep(0.10, 0.62, length((UV - vec2(0.5, 0.42)) * vec2(1.0, 0.85)));
		uv += vec2(sin(UV.y * 10.0 - cloth.x + UV.x * 4.0), 0.6 * sin(UV.x * 9.0 - cloth.x * 0.8)) * loose * cloth.y * TEXTURE_PIXEL_SIZE;
	}
	COLOR = actor(texture(TEXTURE, uv) * ink, UV / TEXTURE_PIXEL_SIZE);
}

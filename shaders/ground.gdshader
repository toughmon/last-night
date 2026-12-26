shader_type canvas_item;
// The painted maps are shown at twice their size; a tiling stone texture puts
// fine grain back so the floor does not look soft.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap;
uniform vec2 map_size = vec2(2048.0, 1152.0);
uniform float amount = 0.5;

void fragment() {
	vec4 c = COLOR; // already includes the chapter tint
	float g = texture(detail, UV * map_size / 230.0).r - 0.5;
	float g2 = texture(detail, UV.yx * map_size.yx / 97.0).r - 0.5;
	float lum = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	c.rgb += (g * 0.7 + g2 * 0.5) * amount * (0.10 + lum * 0.55);
	COLOR = c;
}

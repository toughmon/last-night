shader_type canvas_item;
// Locked legendary: only the outline of the figure is given away.
void fragment() {
	vec4 c = COLOR;
	vec2 px = TEXTURE_PIXEL_SIZE * 5.0;
	float inside = min(min(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
			min(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
	float lum = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	vec3 shade = vec3(0.035, 0.028, 0.04) + vec3(0.62, 0.36, 0.14) * smoothstep(0.38, 0.85, lum);
	c.rgb = mix(vec3(0.46, 0.34, 0.19), shade, smoothstep(0.2, 0.9, inside));
	COLOR = c;
}

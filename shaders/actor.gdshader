shader_type canvas_item;
#include "actor.gdshaderinc"

void fragment() {
	COLOR = actor(COLOR, UV);
}

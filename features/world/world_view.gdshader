shader_type canvas_item;
// Draws the simulation grid. The sprite's texture is the raw grid (R8: one byte per cell, low 7 bits
// = material id, high bit = shade). Colors come from lookup tables, so the CPU never builds a
// pixel buffer. Keep BORDER_ID equal to MaterialData.BORDER_ID.

uniform sampler2D palette : filter_nearest, repeat_disable;         // 256 x 1: cell byte -> color
uniform sampler2D source_palette : filter_nearest, repeat_disable;  // 256 x 1: (material << 1 | checker) -> color
uniform sampler2D source_map : filter_nearest, repeat_disable;      // R8 per cell: material a source emits (0 = none)

const int BORDER_ID = 127;

int to_byte(float value) {
	return int(value * 255.0 + 0.5);   // + 0.5 avoids rounding errors
}

void fragment() {
	int cell_byte = to_byte(texture(TEXTURE, UV).r);
	COLOR = texelFetch(palette, ivec2(cell_byte, 0), 0);
	// A source is an indestructible BORDER cell in the grid; the material it emits is in source_map.
	if ((cell_byte & BORDER_ID) == BORDER_ID) {
		int emits = to_byte(texture(source_map, UV).r);
		if (emits != 0) {
			ivec2 cell = ivec2(floor(UV * vec2(textureSize(TEXTURE, 0))));
			COLOR = texelFetch(source_palette, ivec2((emits << 1) | ((cell.x + cell.y) & 1), 0), 0);
		}
	}
}

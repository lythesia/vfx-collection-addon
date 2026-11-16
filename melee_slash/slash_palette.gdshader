shader_type canvas_item;
render_mode unshaded;

uniform vec4 palette[5] : source_color;
uniform int color_count = 5;

void fragment() {
	// UV.x: inner -> outer edge. UV.y: old -> newly created trail.
	float brightness = clamp(UV.x * 0.58 + UV.y * 0.42, 0.0, 1.0);
	int index = min(int(floor(brightness * float(color_count))), color_count - 1);
	COLOR = vec4(palette[index].rgb, 1.0);
}

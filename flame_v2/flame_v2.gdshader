shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://addons/vfx_collection/flame_v2/flame_common.gdshaderinc"

void fragment() {
	vec2 p = UV * source_size;
	float height = clamp((shape_bottom - p.y) / max(shape_bottom - shape_top, 1.0), 0.0, 1.0);
	vec2 q = warped_position(p, height);
	vec2 flow = advected_position(p) / noise_size_px + noise_offset;
	float broad = texture(noise_texture, flow).r - 0.5;
	float fine = texture(noise_texture, flow * 2.0 + vec2(0.31, 0.67)).r - 0.5;
	float density = contour(q) + (broad * broad_strength + fine * fine_strength) * smoothstep(0.0, 0.22, height);
	density -= breakup_depth(p, height);
	// Top/bottom bounds are part of the silhouette, never a full-quad flame.
	if (q.y < shape_top || p.y >= shape_bottom) { density = -1.0; }
	COLOR = colorize(density, height);
	if (show_source) {
		float alpha = step(0.0001, contour(p));
		COLOR = vec4(vec3(alpha), alpha);
	}
}

shader_type canvas_item;
render_mode unshaded, blend_disabled;
#include "res://addons/vfx_collection/flame_v2/flame_common.gdshaderinc"

uniform float erosion = 1.2;
uniform float cut_threshold = 0.76;
uniform float bottom_noise = 0.08;

void fragment() {
	vec2 p = UV * source_size;
	float height = clamp((shape_bottom - p.y) / max(shape_bottom - shape_top, 1.0), 0.0, 1.0);
	vec2 q = warped_position(p, height);
	vec2 flow = advected_position(p) / noise_size_px + noise_offset;
	float broad = texture(noise_texture, flow).r - 0.5;
	float fine = texture(noise_texture, flow * 2.0 + vec2(0.31, 0.67)).r - 0.5;
	float noise = (broad * broad_strength + fine * fine_strength) / 13.0;
	float base_value = 1.0 - contour(q) / shape_radius;
	float value = base_value + noise * erosion * mix(bottom_noise, 1.0, height);
	float density = (cut_threshold - value) * shape_radius - breakup_depth(p, height);
	COLOR = colorize(density, height);
	if (show_source) {
		float alpha = step(0.0001, contour(p));
		COLOR = vec4(vec3(alpha), alpha);
	}
}

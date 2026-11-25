uniform sampler2D shape_field : filter_linear, repeat_disable;
uniform sampler2D noise_texture : filter_linear, repeat_enable;
uniform vec2 source_size = vec2(52.0, 62.0);
uniform float shape_top = 10.0;
uniform float shape_bottom = 62.0;
uniform float shape_radius = 16.0;
uniform vec4 palette[4] : source_color;
uniform vec3 band_depths = vec3(1.2, 4.0, 8.0);
uniform float hot_height = 0.7;
uniform float core_height = 0.35;
uniform vec2 noise_size_px = vec2(128.0, 192.0);
uniform vec2 noise_offset = vec2(0.0);
uniform float broad_strength = 10.0;
uniform float fine_strength = 3.0;
uniform vec2 breakup_size_px = vec2(128.0, 96.0);
uniform float breakup_strength = 11.0;
uniform float flow_speed = 22.0;
uniform float sway = 3.0;
uniform float sway_speed = 2.8;
uniform float height_pulse = 2.0;
uniform float animation_time = 0.0;
uniform bool show_source = false;

vec2 advected_position(vec2 p) {
	// Screen Y points down. Increasing sample Y moves the visible pattern UP.
	return p + vec2(0.0, animation_time * flow_speed);
}

float breakup_depth(vec2 p, float height) {
	// Wide, vertically short noise cells cut necks rather than adding speckles.
	// All samples share the same advected position, so their world speed agrees.
	vec2 uv = advected_position(p) / breakup_size_px + noise_offset + vec2(0.17, 0.43);
	float ridge = smoothstep(0.45, 0.68, texture(noise_texture, uv).r);
	return ridge * breakup_strength * smoothstep(0.08, 0.7, height);
}

float contour(vec2 p) {
	if (p.x < 0.0 || p.y < 0.0 || p.x >= source_size.x || p.y >= source_size.y) {
		return -1000.0;
	}
	return texture(shape_field, p / source_size).r;
}

vec4 colorize(float density, float height) {
	int band = 0;
	if (density >= band_depths.x) { band = 1; }
	if (density >= band_depths.y && height < hot_height) { band = 2; }
	if (density >= band_depths.z && height < min(core_height, hot_height)) { band = 3; }
	float alpha = step(0.0001, density);
	return vec4(palette[band].rgb * alpha, alpha);
}

vec2 warped_position(vec2 p, float height) {
	p.x -= sin(animation_time * sway_speed - height * 4.5) * sway * height * height;
	p.y += sin(animation_time * 3.1) * height_pulse * height;
	return p;
}

shader_type canvas_item;
// Binary alpha in the low-resolution viewport; transparency is applied once
// by the output sprite. This avoids dark fringes from repeated alpha blending.
render_mode unshaded, blend_disabled;

uniform sampler2D noise_texture : repeat_enable, filter_linear;
uniform vec2 size_px = vec2(32.0, 48.0);
uniform bool floating_base = false;
uniform float bottom_depth_px = 12.0;
uniform float bottom_turbulence = 0.8;
uniform float base_width_px = 28.0;
uniform float top_taper = 0.7;
uniform float taper_curve = 0.8;
uniform vec4 palette[3] : source_color;
uniform float rim_threshold = 0.12;
uniform float core_threshold = 0.48;
uniform bool core_enabled = true;
uniform vec2 noise_size_px = vec2(96.0, 160.0);
uniform vec2 noise_offset = vec2(0.0);
uniform float turbulence = 1.2;
uniform float rise_speed = 24.0;
uniform float animation_time = 0.0;
uniform bool front_overlay = false;
uniform vec2 coverage_center = vec2(0.5, 0.64);
uniform vec2 coverage_size = vec2(0.72, 0.55);
uniform float coverage_threshold = 0.52;
uniform float flash_strength = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0);
uniform vec3 flash_weights = vec3(0.15, 1.0, 1.0);

void fragment() {
	vec2 p = UV * size_px;
	float height = 1.0 - UV.y;
	// Fit a complete lower half-ellipse inside the same drawing area, leaving
	// one transparent row below it. Above its equator the original fire rises.
	float base_y = size_px.y - 1.0 - bottom_depth_px;
	if (floating_base) {
		height = max((base_y - p.y) / base_y, 0.0);
	}
	// Increasing sample Y moves the visible pattern upward, since screen Y is down.
	vec2 flow_uv = (p + vec2(0.0, animation_time * rise_speed)) / noise_size_px + noise_offset;
	float broad_noise = texture(noise_texture, flow_uv).r;
	float fine_noise = texture(noise_texture, flow_uv * vec2(1.93, 1.37) + vec2(0.31, 0.67)).r;
	float noise_value = mix(broad_noise, fine_noise, 0.25) * 2.0 - 1.0;
	float bottom_radius_scale = 1.0;
	if (floating_base) {
		// Advect the SAME noise through the lower lobe and the upper flame. Fade
		// the deformation into the sides above the equator to avoid a fixed seam.
		float influence = 1.0 - smoothstep(0.0, 0.35, height);
		float strength = min(turbulence * bottom_turbulence * 0.5, 0.65);
		// Vary within the original envelope rather than pushing below its bottom
		// and clipping. The radius stays positive even at maximum turbulence.
		bottom_radius_scale = 1.0 - strength * (0.5 - 0.5 * noise_value) * influence;
	}
	float half_width = 0.5 * base_width_px * mix(1.0, pow(1.0 - height, taper_curve), top_taper);
	float side = 1.0 - abs(p.x - size_px.x * 0.5) / (max(half_width, 0.5) * bottom_radius_scale);
	// Suppress noise at the base to keep it attached; attenuate toward the top
	// so tips disappear inside the drawing area rather than being hard-clipped.
	float agitation = noise_value * turbulence * 0.75 * smoothstep(0.0, 0.22, height) * (1.0 - smoothstep(0.7, 1.0, height));
	float density = min(side, 1.0 - height) + agitation - height * 0.30;
	if (floating_base && p.y >= base_y) {
		vec2 lower_lobe = vec2(
			(p.x - size_px.x * 0.5) / max(0.5 * base_width_px, 0.5),
			(p.y - base_y) / bottom_depth_px);
		// Shape the density itself so all three color bands close at the bottom,
		// rather than cropping the bright core with an unrelated alpha mask.
		density = 1.0 - length(lower_lobe) / bottom_radius_scale;
	}

	if (front_overlay) {
		vec2 radius = max(coverage_size * 0.5, vec2(0.0001));
		float coverage = 1.0 - length((UV - coverage_center) / radius);
		float passing_noise = texture(noise_texture, flow_uv * vec2(1.17, 0.83) + vec2(0.73, 0.19)).r;
		// A soft spatial envelope with a hard threshold yields pixel tongues,
		// not a permanently translucent copy of the complete back flame.
		float patch = passing_noise * smoothstep(0.0, 0.45, coverage);
		density = min(density, (patch - coverage_threshold) * 5.0);
		if (coverage_size.x <= 0.0 || coverage_size.y <= 0.0) {
			density = -1.0;
		}
	}

	int band = 0;
	if (core_enabled && density >= core_threshold) {
		band = 2;
	} else if (density >= rim_threshold) {
		band = 1;
	}
	vec3 color = mix(palette[band].rgb, flash_color.rgb, flash_strength * flash_weights[band]);
	float alpha = step(0.00001, density);
	COLOR = vec4(color * alpha, alpha);
}

shader_type canvas_item;
render_mode unshaded;

uniform vec4 head_color : source_color = vec4(0.91, 1.0, 0.96, 1.0);
uniform vec4 body_color : source_color = vec4(0.35, 0.87, 0.81, 1.0);
uniform vec4 tail_color : source_color = vec4(0.15, 0.48, 0.58, 1.0);
uniform float head_fraction = 0.18;
uniform float tail_fraction = 0.32;
uniform float tail_dissolve = 0.25;

void fragment() {
	float age = clamp(UV.x, 0.0, 1.0);
	vec4 ink = body_color;
	if (age < head_fraction) {
		ink = head_color;
	} else if (age > 1.0 - tail_fraction) {
		ink = tail_color;
	}
	// 仅在最末端挖去少量像素，不产生额外颜色或半透明雾边。
	vec2 cell = floor(FRAGCOORD.xy);
	float noise = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	if (noise < smoothstep(0.78, 1.0, age) * tail_dissolve) {
		discard;
	}
	COLOR = ink;
}

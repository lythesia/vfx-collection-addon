shader_type canvas_item;
render_mode unshaded, blend_disabled;
// 状态着色器：在低分辨率画布上逐格判断属于哪块云团、明暗编号是多少。
// 输出 R = 明暗编号 / 3（1 暗部，2 主体，3 亮部），G = 云团编号 / (MAX_PUFFS - 1)，A = 是否在云内。

#include "res://addons/vfx_collection/thunder_cloud/opensimplex2s.gdshaderinc"

const int MAX_PUFFS = 16;

uniform vec2 canvas_size = vec2(120.0, 56.0);
uniform int puff_count = 0;
// xy = 中心（格），zw = 横向 / 纵向半轴（格）。数组按绘制顺序，越靠后越在前排。
uniform vec4 puff_shapes[MAX_PUFFS];
// x = 暗部开关，y = 旋转（弧度），z = 分界线起伏相位，w = 亮部椭圆的横向摆动（半径比例）。
uniform vec4 puff_params[MAX_PUFFS];

uniform float warp_amount = 0.85;
uniform float noise_scale = 0.18;
uniform vec2 noise_offset = vec2(0.0);
uniform int noise_seed = 0;

uniform float shadow_edge = 0.57;
uniform float fold_amplitude = 0.11;
uniform float fold_frequency = 3.2;
uniform float shadow_tilt = 0.12;
uniform vec2 highlight_a_center = vec2(-0.15, -0.42);
uniform vec2 highlight_a_radius = vec2(0.65, 0.68);
uniform vec2 highlight_b_center = vec2(0.23, -0.04);
uniform vec2 highlight_b_radius = vec2(0.6, 0.43);

bool in_ellipse(vec2 q, vec2 center, vec2 radius) {
	vec2 a = (q - center) / radius;
	return dot(a, a) <= 1.0;
}

void fragment() {
	vec2 p = floor(UV * canvas_size) + vec2(0.5);
	vec2 noise_position = p * noise_scale + noise_offset;
	vec2 warp = vec2(
		opensimplex2s(noise_position, noise_seed),
		opensimplex2s(noise_position, noise_seed + 1)) * warp_amount;

	int puff = -1;
	int shade = 0;
	// 从前排往后检查，找到第一块包含当前格的云团就停止。
	for (int i = puff_count - 1; i >= 0; i--) {
		vec4 shape = puff_shapes[i];
		vec4 params = puff_params[i];
		vec2 offset = p - shape.xy + warp;
		float c = cos(params.y);
		float s = sin(params.y);
		vec2 q = vec2(c * offset.x + s * offset.y, c * offset.y - s * offset.x) / shape.zw;
		if (dot(q, q) > 1.0) {
			continue;
		}
		shade = 2;
		if (params.x > 0.5) {
			float fold = sin(q.x * fold_frequency + params.z) * fold_amplitude;
			float edge = shadow_edge + fold - q.x * shadow_tilt;
			if (q.y > edge) {
				shade = 1;
			}
		}
		vec2 a_center = highlight_a_center + vec2(params.w, 0.0);
		if (in_ellipse(q, a_center, highlight_a_radius)
				&& !in_ellipse(q, highlight_b_center, highlight_b_radius)) {
			shade = 3;
		}
		puff = i;
		break;
	}
	if (puff < 0) {
		COLOR = vec4(0.0);
	} else {
		COLOR = vec4(float(shade) / 3.0, float(puff) / float(MAX_PUFFS - 1), 0.0, 1.0);
	}
}

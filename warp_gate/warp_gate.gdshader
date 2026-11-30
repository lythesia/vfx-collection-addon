shader_type canvas_item;
render_mode unshaded;
// 像素传送门：逐格计算，四层从后往前依次为 地面光斑 → 门内 → 门环（含外缘尖角）→ 碎片。
// 所有随时间变化的项都只用共同相位 P 的整数倍，P 走完一圈 [0, TAU) 时画面回到起点。
// 颜色先算成调色板色级（0 最暗 … 5 骨白），再按各层的提亮级数上移，所以画面始终只有这 6 种颜色。

uniform vec2 canvas_size = vec2(32.0, 48.0);
// 共同时间相位 P = TAU * 本轮进度。
uniform float phase = 0.0;

uniform bool show_ring = true;
uniform bool show_interior = true;
uniform bool show_shards = true;
uniform bool show_ground = true;

// 门环椭圆：中心和横纵半轴（格），以及伸缩幅度（格）。纵向半轴变大多少，中心就上移多少，底部不动。
uniform vec2 gate_center = vec2(16.0, 23.0);
uniform vec2 gate_radius = vec2(10.5, 18.0);
uniform vec2 radius_breathe = vec2(0.065, 0.13);
// 门环中心线的比例距离，以及三次 / 七次轮廓起伏的幅度。
uniform float ring_center = 0.94;
uniform vec2 outline_wobble = vec2(0.035, 0.015);
// 深色带比例差限值 = band_width + 明暗值 * band_breathe。
uniform float band_width = 0.15;
uniform float band_breathe = 0.025;
// 浅蓝 / 骨白判断前给偏差加的正弦偏移幅度。
uniform float line_sway = 0.032;
// 外缘尖角：只保留 sin 超过分界线的波峰，再乘长度换算成向外伸出的比例距离。
uniform float spike_threshold = 0.62;
uniform float spike_length = 0.35;
// 传送闪光时分界线降低的量（尖角变多变长）。增长部分在门顶减弱，避免超出画布。
uniform float spike_surge = 0.0;

// 碎片轨道的横纵半轴（格），中心与门环相同；显影值低于 shard_visibility 时隐藏。
uniform vec2 shard_orbit = vec2(13.5, 20.5);
uniform float shard_visibility = -0.3;

uniform vec2 ground_center = vec2(16.0, 43.5);
uniform vec2 ground_radius = vec2(14.0, 2.5);
uniform float ripple_density = 18.0;

// 传送触发：各层提亮的调色板级数，以及门内纹理值的额外偏移（蓄力时亮纹变多）。
uniform int ring_boost = 0;
uniform int interior_boost = 0;
uniform int ground_boost = 0;
uniform float interior_bias = 0.0;

uniform vec4 void_color : source_color = vec4(0.043, 0.047, 0.11, 1.0);
uniform vec4 gray_color : source_color = vec4(0.2, 0.22, 0.32, 1.0);
uniform vec4 deep_color : source_color = vec4(0.14, 0.26, 0.56, 1.0);
uniform vec4 cyan_color : source_color = vec4(0.23, 0.6, 0.88, 1.0);
uniform vec4 light_color : source_color = vec4(0.54, 0.83, 1.0, 1.0);
uniform vec4 bone_color : source_color = vec4(0.945, 0.918, 0.84, 1.0);

const int LV_VOID = 0;
const int LV_GRAY = 1;
const int LV_DEEP = 2;
const int LV_CYAN = 3;
const int LV_LIGHT = 4;
const int LV_BONE = 5;

vec3 palette(int level) {
	if (level <= LV_VOID) return void_color.rgb;
	if (level == LV_GRAY) return gray_color.rgb;
	if (level == LV_DEEP) return deep_color.rgb;
	if (level == LV_CYAN) return cyan_color.rgb;
	if (level == LV_LIGHT) return light_color.rgb;
	return bone_color.rgb;
}

vec4 boosted(int level, int boost, float alpha) {
	return vec4(palette(min(level + boost, LV_BONE)), alpha);
}

vec4 ground(vec2 p, float P) {
	vec2 q = (p - ground_center) / ground_radius;
	float g = length(q);
	if (g > 1.0) {
		return vec4(0.0);
	}
	float w = sin(ripple_density * g - 2.0 * P + sin(3.0 * atan(q.y, q.x)));
	int level = LV_DEEP;
	float alpha = 0.5;
	if (g < 0.85 && w > 0.25) {
		level = LV_CYAN;
		alpha = 0.75;
	}
	if (g < 0.55 && w > 0.8) {
		level = LV_LIGHT;
		alpha = 1.0;
	}
	return boosted(level, ground_boost, min(alpha + 0.25 * float(ground_boost), 1.0));
}

vec4 interior(float r, float a, float P) {
	// 8r 让同一条纹在不同半径处偏到不同角度，直条纹被拧成螺旋；第二组 -7r 反向弯曲、反向转动。
	float m = sin(2.0 * a + 8.0 * r - P) + 0.5 * sin(3.0 * a - 7.0 * r + 2.0 * P) + interior_bias;
	int level = LV_VOID;
	if (r > 0.25 && m > 0.0) {
		level = LV_GRAY;
	}
	if (r > 0.42 && m > 0.7) {
		level = LV_DEEP;
	}
	if (r > 0.76 && m > 1.15) {
		level = LV_CYAN;
	}
	return boosted(level, interior_boost, 1.0);
}

void fragment() {
	vec2 cell = floor(UV * canvas_size);
	vec2 p = cell + vec2(0.5);
	float P = phase;
	vec4 color = vec4(0.0);

	if (show_ground) {
		color = ground(p, P);
	}

	float breathe = sin(P);
	vec2 radius = gate_radius + radius_breathe * breathe;
	vec2 center = gate_center - vec2(0.0, radius_breathe.y * breathe);
	vec2 q = (p - center) / radius;
	float r = length(q);
	float a = atan(q.y, q.x);
	float line = ring_center + outline_wobble.x * sin(3.0 * a - P) + outline_wobble.y * sin(7.0 * a + 2.0 * P);
	float offset = r - line;
	float e = abs(offset);
	float b = 0.55 * sin(3.0 * a - 2.0 * P + 1.5 * r)
			+ 0.3 * sin(7.0 * a - 3.0 * P)
			+ 0.15 * sin(11.0 * a + P);
	float limit = band_width + b * band_breathe;

	if (show_interior && offset < 0.0) {
		color = interior(r, a, P);
	}
	if (show_ring) {
		// 外缘尖角把门环外半边整体往外推：青蓝主体伸进尖角，外圈深蓝跟着包住尖端。
		float wave = sin(5.0 * a - 2.0 * P);
		float spike = max(0.0, wave - spike_threshold) * spike_length;
		float surge = max(0.0, wave - spike_threshold + spike_surge) * spike_length - spike;
		spike += surge * (1.0 - smoothstep(0.55, 0.9, -q.y / max(r, 0.001)));
		float band = offset > 0.0 ? max(offset - spike, 0.0) : e;
		if (band < limit) {
			int level = LV_DEEP;
			if (band < 0.095 && b > -0.65) {
				level = LV_CYAN;
			}
			// 带符号的偏差加正弦偏移，亮线在深色带里来回摆；青蓝层仍用原中心线。
			float d = offset + line_sway * sin(5.0 * a - 3.0 * P);
			if (abs(d) < 0.065 && b > -0.2) {
				level = LV_LIGHT;
			}
			if (abs(d) < 0.034 && b > 0.25) {
				level = LV_BONE;
			}
			color = boosted(level, ring_boost, 1.0);
		}
	}

	if (show_shards) {
		for (int i = 0; i < 3; i++) {
			float k = float(i);
			float angle = P + k * TAU / 3.0;
			vec2 position = gate_center + vec2(cos(angle), sin(angle)) * shard_orbit;
			float visible = sin(2.0 * P + k * 2.4);
			if (all(equal(floor(position), cell)) && visible > shard_visibility) {
				color = vec4(palette(visible > 0.7 ? LV_BONE : LV_LIGHT), 1.0);
			}
		}
	}

	COLOR = color;
}

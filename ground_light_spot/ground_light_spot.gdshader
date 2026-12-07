shader_type canvas_item;
render_mode unshaded;
// 像素地面光斑：逐格计算的椭圆波纹，与 WarpGate 门底光斑的算法相同。
// 随时间变化的项只用共同相位 P 的整数倍，P 走完一圈 [0, TAU) 时画面回到起点。
// 颜色先算成色级（0 深蓝 … 3 骨白），再按提亮级数上移；不透明度跟随原色级，每提亮一级再加 boost_alpha。

uniform vec2 canvas_size = vec2(32.0, 9.0);
// 共同时间相位 P = TAU * 本轮进度。
uniform float phase = 0.0;

// 椭圆中心和横纵半轴（格，从画布左上角算起）。
uniform vec2 center = vec2(16.0, 4.5);
uniform vec2 radius = vec2(14.0, 2.5);
// 波纹疏密：比例距离乘这个数再取正弦。
uniform float ripple_density = 18.0;

// 提亮的色级数。
uniform int boost = 0;

// 深蓝 / 青蓝 / 浅蓝三圈的不透明度，以及每提亮一级增加的不透明度（结果上限 1）。
uniform float deep_alpha = 0.5;
uniform float cyan_alpha = 0.75;
uniform float light_alpha = 1.0;
uniform float boost_alpha = 0.25;

uniform vec4 deep_color : source_color = vec4(0.14, 0.26, 0.56, 1.0);
uniform vec4 cyan_color : source_color = vec4(0.23, 0.6, 0.88, 1.0);
uniform vec4 light_color : source_color = vec4(0.54, 0.83, 1.0, 1.0);
uniform vec4 bone_color : source_color = vec4(0.945, 0.918, 0.84, 1.0);

const int LV_DEEP = 0;
const int LV_CYAN = 1;
const int LV_LIGHT = 2;
const int LV_BONE = 3;

vec3 palette(int level) {
	if (level <= LV_DEEP) return deep_color.rgb;
	if (level == LV_CYAN) return cyan_color.rgb;
	if (level == LV_LIGHT) return light_color.rgb;
	return bone_color.rgb;
}

void fragment() {
	vec2 p = floor(UV * canvas_size) + vec2(0.5);
	vec2 q = (p - center) / radius;
	float g = length(q);
	vec4 color = vec4(0.0);
	if (g <= 1.0) {
		float w = sin(ripple_density * g - 2.0 * phase + sin(3.0 * atan(q.y, q.x)));
		int level = LV_DEEP;
		float alpha = deep_alpha;
		if (g < 0.85 && w > 0.25) {
			level = LV_CYAN;
			alpha = cyan_alpha;
		}
		if (g < 0.55 && w > 0.8) {
			level = LV_LIGHT;
			alpha = light_alpha;
		}
		color = vec4(palette(min(level + boost, LV_BONE)), clamp(alpha + boost_alpha * float(boost), 0.0, 1.0));
	}
	COLOR = color;
}

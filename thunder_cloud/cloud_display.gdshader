shader_type canvas_item;
render_mode unshaded;
// 显示着色器：读取状态画布的明暗编号选调色板颜色；放电时按云团编号找到对应云团，
// 离放电点越近提亮越多，再按明暗编号决定提亮的级数。

const int MAX_PUFFS = 16;

uniform vec4 dark_color : source_color = vec4(0.149, 0.169, 0.267, 1.0);
uniform vec4 main_color : source_color = vec4(0.247, 0.278, 0.4, 1.0);
uniform vec4 light_color : source_color = vec4(0.408, 0.451, 0.604, 1.0);
uniform vec4 flash_color : source_color = vec4(0.541, 0.831, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.945, 0.918, 0.839, 1.0);

uniform vec4 puff_shapes[MAX_PUFFS];
uniform vec2 flash_point = vec2(0.0);
uniform float flash_strength = 0.0;
// 起点云团的编号，固定满亮；-1 表示没有。
uniform int flash_source = -1;
// 其他云团以自身半径为单位计算到放电点的距离：1 倍半径内满亮，flash_reach 倍半径外不受影响。
// flash_reach <= 1 时只有起点云团发亮。
uniform float flash_reach = 2.5;
// 满亮时暗部 / 主体 / 亮部分别提升的调色板级数。
uniform vec3 flash_boost = vec3(1.0, 2.0, 2.0);

void fragment() {
	vec4 state = texelFetch(TEXTURE, ivec2(UV * vec2(textureSize(TEXTURE, 0))), 0);
	if (state.a < 0.5) {
		COLOR = vec4(0.0);
	} else {
		int shade = clamp(int(round(state.r * 3.0)), 1, 3);
		int puff = clamp(int(round(state.g * float(MAX_PUFFS - 1))), 0, MAX_PUFFS - 1);
		float falloff = 0.0;
		if (puff == flash_source) {
			falloff = 1.0;
		} else if (flash_reach > 1.0) {
			vec4 shape = puff_shapes[puff];
			float distance_in_radii = length((flash_point - shape.xy) / max(shape.zw, vec2(0.001)));
			falloff = clamp((flash_reach - distance_in_radii) / (flash_reach - 1.0), 0.0, 1.0);
		}
		float light = flash_strength * falloff;
		int level = clamp(int(floor(float(shade) + light * flash_boost[shade - 1] + 0.001)), 1, 5);
		vec4 colors[5] = vec4[5](dark_color, main_color, light_color, flash_color, core_color);
		COLOR = colors[level - 1];
	}
}

// OpenSimplex2S（平滑单纯形 / SuperSimplex）2D 噪声，移植自 KdotJPG/OpenSimplex2（CC0）。
// 用整数哈希代替置换表，返回值约在 [-1, 1]。

const float OS2S_SKEW = 0.366025403784439;
const float OS2S_UNSKEW = -0.21132486540518713;
const float OS2S_RSQUARED = 0.6666666666666666;
const float OS2S_NORMALIZER = 0.05481866495625118;

float os2s_vertex(ivec2 lattice, vec2 d, int seed) {
	float a = OS2S_RSQUARED - dot(d, d);
	if (a <= 0.0) {
		return 0.0;
	}
	uint h = uint(lattice.x) * 0x8da6b343u ^ uint(lattice.y) * 0xd8163841u ^ uint(seed) * 0xcb1ab31fu;
	h ^= h >> 15u;
	h *= 0x2c1b3c6du;
	h ^= h >> 12u;
	h *= 0x297a2d39u;
	h ^= h >> 15u;
	// 24 个方向，整体偏转半格，避免梯度落在坐标轴上。
	float angle = (float(h % 24u) + 0.5) * (TAU / 24.0);
	a *= a;
	return a * a * dot(vec2(cos(angle), sin(angle)), d) / OS2S_NORMALIZER;
}

float opensimplex2s(vec2 position, int seed) {
	vec2 skewed = position + (position.x + position.y) * OS2S_SKEW;
	vec2 base = floor(skewed);
	vec2 i = skewed - base;
	ivec2 b = ivec2(base);
	float t = (i.x + i.y) * OS2S_UNSKEW;
	vec2 d0 = i + t;
	const float U = OS2S_UNSKEW;

	float value = os2s_vertex(b, d0, seed);
	value += os2s_vertex(b + ivec2(1, 1), d0 - vec2(1.0 + 2.0 * U), seed);
	float xmyi = i.x - i.y;
	if (t < U) {
		if (i.x + xmyi > 1.0) {
			value += os2s_vertex(b + ivec2(2, 1), d0 - vec2(2.0 + 3.0 * U, 1.0 + 3.0 * U), seed);
		} else {
			value += os2s_vertex(b + ivec2(0, 1), d0 - vec2(U, 1.0 + U), seed);
		}
		if (i.y - xmyi > 1.0) {
			value += os2s_vertex(b + ivec2(1, 2), d0 - vec2(1.0 + 3.0 * U, 2.0 + 3.0 * U), seed);
		} else {
			value += os2s_vertex(b + ivec2(1, 0), d0 - vec2(1.0 + U, U), seed);
		}
	} else {
		if (i.x + xmyi < 0.0) {
			value += os2s_vertex(b + ivec2(-1, 0), d0 + vec2(1.0 + U, U), seed);
		} else {
			value += os2s_vertex(b + ivec2(1, 0), d0 - vec2(1.0 + U, U), seed);
		}
		if (i.y < xmyi) {
			value += os2s_vertex(b + ivec2(0, -1), d0 + vec2(U, 1.0 + U), seed);
		} else {
			value += os2s_vertex(b + ivec2(0, 1), d0 - vec2(U, 1.0 + U), seed);
		}
	}
	return value;
}

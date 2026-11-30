shader_type canvas_item;
render_mode unshaded;

// 角色替身：按源贴图的像素格计算，四周多留 margin 格画光晕。
// 坐标都以源区域左上角为原点、以贴图像素（格）为单位。
uniform sampler2D sprite_texture : filter_nearest;
uniform vec2 texture_size = vec2(1.0);
// 源区域：xy 为左上角，zw 为尺寸（格）。
uniform vec4 source_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform bvec2 flip = bvec2(false);
uniform float margin = 2.0;

// 0~1：亮度高的像素先变白，最后整体变骨白。
uniform float white = 0.0;
// 0~1：精灵向球心收拢，同时球从球心长大，到 1 时只剩圆球。
uniform float sphere = 0.0;
uniform vec2 ball_center = vec2(0.5);
uniform float ball_radius = 3.5;
// sphere = 1 时精灵缩小到 1 / (1 + sprite_pull)。
uniform float sprite_pull = 2.0;
uniform bool show_rim = true;
uniform bool show_halo = true;

uniform vec4 cyan_color : source_color = vec4(0.227, 0.6, 0.878, 1.0);
uniform vec4 light_color : source_color = vec4(0.541, 0.831, 1.0, 1.0);
uniform vec4 bone_color : source_color = vec4(0.945, 0.918, 0.839, 1.0);

vec4 sample_sprite(vec2 texel) {
    vec2 size = source_rect.zw;
    if (any(lessThan(texel, vec2(0.0))) || any(greaterThanEqual(texel, size))) {
        return vec4(0.0);
    }
    vec2 p = floor(texel) + 0.5;
    if (flip.x) p.x = size.x - p.x;
    if (flip.y) p.y = size.y - p.y;
    return texture(sprite_texture, (source_rect.xy + p) / texture_size);
}

vec2 pulled(vec2 c) {
    return ball_center + (c - ball_center) * (1.0 + sprite_pull * sphere);
}

bool inside(vec2 c) {
    float dist = length(c - ball_center);
    if (dist < ball_radius * sphere) {
        return true;
    }
    // 精灵部分被一个从整张图收缩到球半径的圆裁掉，sphere = 1 时只剩球。
    float limit = mix(length(source_rect.zw), ball_radius, sphere);
    return dist < limit && sample_sprite(pulled(c)).a > 0.5;
}

bool touches(vec2 c) {
    return inside(c + vec2(1.0, 0.0)) || inside(c - vec2(1.0, 0.0))
        || inside(c + vec2(0.0, 1.0)) || inside(c - vec2(0.0, 1.0));
}

bool is_edge(vec2 c) {
    return !inside(c + vec2(1.0, 0.0)) || !inside(c - vec2(1.0, 0.0))
        || !inside(c + vec2(0.0, 1.0)) || !inside(c - vec2(0.0, 1.0));
}

void fragment() {
    vec2 cells = source_rect.zw + 2.0 * margin;
    vec2 c = floor(UV * cells) + 0.5 - margin;
    if (inside(c)) {
        vec4 src = sample_sprite(pulled(c));
        vec3 rgb = src.a > 0.5 ? src.rgb : bone_color.rgb;
        // 热度 = 亮度 × 0.5 + 变白进度：亮像素先过阈值，先浅蓝后骨白。
        float heat = dot(rgb, vec3(0.299, 0.587, 0.114)) * 0.5 + white * 1.25;
        if (heat > 1.0) {
            rgb = bone_color.rgb;
        } else if (heat > 0.75) {
            rgb = light_color.rgb;
        }
        if (show_rim && white > 0.6 && is_edge(c)) {
            rgb = light_color.rgb;
        }
        COLOR = vec4(rgb, 1.0);
    } else if (show_halo && white > 0.8 && touches(c)) {
        COLOR = vec4(cyan_color.rgb, 1.0);
    } else {
        COLOR = vec4(0.0);
    }
}

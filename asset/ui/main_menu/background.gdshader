shader_type canvas_item;

// --- Hue（色相：限制在紅色附近）---
// 勾選時強制將顏色鎖在紅色系附近；取消勾選則只對原圖顏色做小幅度偏移
uniform bool lock_to_red_hue = true;
uniform float hue_center : hint_range(0.0, 1.0) = 0.0; // 0.0 為正紅
uniform float hue_range : hint_range(0.0, 0.2) = 0.04; // 0.04 約在偏紫紅到偏橘紅之間
uniform float hue_speed : hint_range(0.0, 5.0) = 0.6;

// --- Saturation（飽和度隨機變化）---
uniform float sat_speed : hint_range(0.0, 5.0) = 0.8;
uniform float sat_min : hint_range(0.0, 2.0) = 0.65;
uniform float sat_max : hint_range(0.0, 2.0) = 1.3;

// --- Brightness（基礎隨機明暗）---
uniform float brightness_speed : hint_range(0.0, 5.0) = 1.0;
uniform float brightness_min : hint_range(0.0, 2.0) = 0.65;
uniform float brightness_max : hint_range(0.0, 2.0) = 1.05;

// --- 燈光閃爍（偶發大幅度跳動）---
uniform float flicker_speed : hint_range(1.0, 30.0) = 14.0;  // 閃爍跳動的速度（越高閃得越短促）
uniform float flicker_chance : hint_range(0.0, 1.0) = 0.06;  // 觸發機率（0.03~0.1 較像偶發）
uniform float flicker_dark : hint_range(0.0, 1.0) = 0.25;    // 突然變暗時的倍率
uniform float flicker_bright : hint_range(1.0, 3.0) = 1.6;   // 突然閃亮時的倍率

// --- GIMP Kaleidoscope（Filters → Distorts → Kaleidoscope）---
uniform float mirror_rotation : hint_range(0.0, 180.0) = 0.0;
uniform float result_rotation : hint_range(0.0, 360.0) = 0.0;
uniform float mirrors : hint_range(2.0, 24.0) = 5.0;
uniform float offset_x : hint_range(0.0, 1.0) = 0.185;
uniform float offset_y : hint_range(0.0, 1.0) = 0.5;
uniform float center_x : hint_range(-1.0, 1.0) = 0.183;
uniform float center_y : hint_range(-1.0, 1.0) = 0.175;
uniform float trim_x : hint_range(0.0, 0.5) = 0.0;
uniform float trim_y : hint_range(0.0, 0.5) = 0.0;
uniform float zoom : hint_range(0.1, 100.0) = 100.0;
uniform float y_spin : hint_range(-1.0, 1.0) = 0.12;
uniform vec2 tex_size = vec2(1024.0, 576.0);

vec3 rgb2hsv(vec3 c) {
    vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
    vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
    float d = q.x - min(q.w, q.y);
    float e = 1.0e-10;
    return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
    vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

// 一維偽隨機函式（回傳 0.0 ~ 1.0）
float hash(float n) {
    return fract(sin(mod(n, 10000.0) * 127.1) * 43758.5453123);
}

// 平滑隨機雜訊：讓數值隨機漂移，但不會像電視雜訊一樣每幀亂跳
float smooth_noise(float t) {
    float i = floor(t);
    float f = fract(t);
    float u = f * f * (3.0 - 2.0 * f);
    return mix(hash(i), hash(i + 1.0), u);
}

float fmod_c(float x, float y) {
    return x - y * trunc(x / y);
}

// Same mapping as gegl:mirrors. Center Y moves with time so the pattern turns.
vec2 kaleidoscope_uv(vec2 uv) {
    float input_scale = zoom / 100.0;
    vec2 origin = vec2(trim_x * tex_size.x, trim_y * tex_size.y);
    vec2 area = vec2(tex_size.x - origin.x, tex_size.y - origin.y);
    float nsegs = max(mirrors, 2.0);
    float angle1 = radians(mirror_rotation);
    float angle2 = radians(result_rotation);
    float cen_x = offset_x * tex_size.x;
    float cen_y = offset_y * tex_size.y;
    float src_y = center_y + TIME * y_spin;
    float off_x = (center_x * (area.x - origin.x) + origin.x) * input_scale;
    float off_y = (src_y * (area.y - origin.y) + origin.y) * input_scale;

    float wx = uv.x * tex_size.x + 0.01;
    float wy = uv.y * tex_size.y - 0.01;
    float dx = wx - cen_x;
    float dy = wy - cen_y;
    float r = sqrt(dx * dx + dy * dy);
    float cx;
    float cy;
    if (r == 0.0) {
        cx = wx + off_x;
        cy = wy + off_y;
    } else {
        float awidth = PI / nsegs;
        float ang = atan(dy, dx) - angle1 - angle2;
        if (ang < 0.0) {
            ang = TAU - fmod_c(abs(ang), TAU);
        }
        float mult = ceil(ang / awidth) - 1.0;
        ang = ang - mult * awidth;
        if (int(mult) % 2 == 1) {
            ang = awidth - ang;
        }
        ang += angle1;
        cx = r * cos(ang) + off_x;
        cy = r * sin(ang) + off_y;
    }

    cx = origin.x + (cx - origin.x) / input_scale;
    cy = origin.y + (cy - origin.y) / input_scale;

    float wdx = cx - origin.x;
    float wdy = cy - origin.y;
    float width_overrun = ceil(wdx / area.x);
    float height_overrun = ceil(wdy / area.y);
    if (cx <= origin.x) {
        if (abs(fmod_c(width_overrun, 2.0)) < 1.0) {
            cx = origin.x - fmod_c(wdx, area.x);
        } else {
            cx = origin.x + area.x + fmod_c(wdx, area.x);
        }
    }
    if (cy <= origin.y) {
        if (abs(fmod_c(height_overrun, 2.0)) < 1.0) {
            cy = origin.y + fmod_c(wdy, area.y);
        } else {
            cy = origin.y + area.y - fmod_c(wdy, area.y);
        }
    }
    if (cx >= origin.x + area.x) {
        if (abs(fmod_c(width_overrun, 2.0)) < 1.0) {
            cx = origin.x + area.x - fmod_c(wdx, area.x);
        } else {
            cx = origin.x + fmod_c(wdx, area.x);
        }
    }
    if (cy >= origin.y + area.y) {
        if (abs(fmod_c(height_overrun, 2.0)) < 1.0) {
            cy = origin.y + area.y - fmod_c(wdy, area.y);
        } else {
            cy = origin.y + fmod_c(wdy, area.y);
        }
    }

    return clamp(vec2(cx / tex_size.x, cy / tex_size.y), vec2(0.0), vec2(0.999));
}

void fragment() {
    vec4 tex_color = texture(TEXTURE, kaleidoscope_uv(UV));
    vec3 hsv = rgb2hsv(tex_color.rgb);

    // 1. Hue：在 -hue_range 到 +hue_range 之間平滑隨機擺動
    float hue_offset = (smooth_noise(TIME * hue_speed) * 2.0 - 1.0) * hue_range;
    if (lock_to_red_hue) {
        hsv.x = fract(hue_center + hue_offset);
    } else {
        hsv.x = fract(hsv.x + hue_offset);
    }

    // 2. Saturation：平滑隨機變化（加常數 17.3 錯開時間軸，避免跟 Hue 同步）
    float sat_wave = smooth_noise(TIME * sat_speed + 17.3);
    hsv.y = clamp(hsv.y * mix(sat_min, sat_max, sat_wave), 0.0, 1.0);

    // 3. Brightness：基礎隨機浮動 + 偶發大幅度燈光閃爍
    float bri_wave = smooth_noise(TIME * brightness_speed + 53.7);
    float brightness = mix(brightness_min, brightness_max, bri_wave);

    float flicker_tick = floor(TIME * flicker_speed);
    if (hash(flicker_tick * 19.19) < flicker_chance) {
        // 抽中閃爍時，隨機決定是瞬間暗掉還是瞬間閃亮
        float is_bright = step(0.5, hash(flicker_tick * 73.1 + 3.7));
        brightness = mix(flicker_dark, flicker_bright, is_bright);
    }

    hsv.z = clamp(hsv.z * brightness, 0.0, 1.0);

    COLOR = vec4(hsv2rgb(hsv), tex_color.a);
}
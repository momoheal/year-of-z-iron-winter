shader_type canvas_item;
// night_post.gdshader — 夜潜后处理：冷调分级 + 暴风雪雾 + 暗角 + 胶片颗粒 + 失温霜边 + 警报红边 + 天亮渐变。
// 色彩脚本 A「暴风雪青灰」（dawn = 0）：除点睛色外压饱和度；暗部推向 #0b0f14 焦油黑。
// 色彩脚本 B「黎明前」（dawn → 1，夜长最后 20%）：冷调退回中性、曝光抬升、北侧天际泛暖、
//   雾与暗角变薄、失温霜边化掉 —— 天亮了，但你还没回到锅炉房通风口。

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D fog_tex : repeat_enable, filter_linear;
uniform vec2 cam_offset = vec2(0.0);
uniform float fog_amount = 0.16;
uniform float vignette = 0.36;
uniform float grain = 0.012;
uniform float desat = 0.18;
// Level materials can shape the atmosphere without changing light or detection logic.
uniform vec3 air_tint = vec3(0.55, 0.66, 0.76);
uniform float wind_speed = 1.0;
uniform vec2 eye_uv = vec2(0.5);
uniform float eye_gain = 0.0;
uniform float frost = 0.0;
uniform float alarm = 0.0;
// 天亮进度 0..1：NightExplore.dawn_grade()（夜长最后 DAWN_WINDOW=20% 内 0→1，已做 smoothstep 缓动）
uniform float dawn = 0.0;
uniform vec3 dawn_tint = vec3(1.0, 0.66, 0.42);   // 黎明暖光：钠灯之外第一种不是人造的暖色
uniform float dawn_gain = 0.62;                   // 天亮时的最大曝光抬升
uniform float dawn_sky = 0.10;                    // 天际线高度（屏幕坐标，0=顶）：暖光从这里漏进来

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float dn = clamp(dawn, 0.0, 1.0);
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	// 暖色高光大气晕散（钠灯 / 油桶火堆 / 炉口爆燃 / 手电中心在极寒雪雾里的柔和泛光）
	vec3 blur_mid = textureLod(screen_tex, SCREEN_UV, 2.4).rgb;
	vec3 blur_far = textureLod(screen_tex, SCREEN_UV, 3.6).rgb;
	vec3 blur = blur_mid * 0.62 + blur_far * 0.38;
	float bl = dot(blur, vec3(0.299, 0.587, 0.114));
	float warmth = clamp((blur.r - blur.b) * 1.35 + 0.15, 0.0, 1.0);
	float bloom_mask = smoothstep(0.36, 0.88, bl) * (0.45 + 0.55 * warmth) * (1.0 - 0.5 * dn);
	c += blur * bloom_mask * 0.24;

	float l = dot(c, vec3(0.299, 0.587, 0.114));
	// 保留高饱和点睛色（火光/CRT/探照灯）：越亮越不去饱和；天亮时整体去饱和减弱（颜色回来了）
	float chroma = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
	float ds = desat * (1.0 - 0.7 * dn) * (1.0 - 0.58 * smoothstep(0.11, 0.44, chroma));
	c = mix(vec3(l), c, 1.0 - ds * (1.0 - smoothstep(0.35, 0.8, l)));
	// 轻微电影胶片 S 曲线对比：压实暗部层次、提亮雪地受光面质感，不丢暗部细节
	vec3 s_curve = c * c * (3.0 - 2.0 * clamp(c, 0.0, 1.0));
	c = mix(c, s_curve, 0.14 * (1.0 - 0.4 * dn));
	// 冷调：暗部偏蓝，亮部略暖 → 天亮时冷调退回中性偏暖
	vec3 cool_tint = mix(vec3(0.85, 0.94, 1.13), vec3(1.04, 0.99, 0.92), dn);
	c = mix(c * cool_tint, c, smoothstep(0.15, 0.7, l));
	// 焦油黑的暗部托底：天亮时被青灰抬起（雪面不再吃光）
	vec3 ink_floor = mix(vec3(0.041, 0.056, 0.076), vec3(0.149, 0.145, 0.145), dn);
	c = mix(ink_floor, c, smoothstep(-0.02, 0.18, l) * (0.35 - 0.2 * dn) + 0.65);

	// 世界坐标锚定的雪雾（随风漂移）；天亮雾变薄、转暖
	vec2 px = (SCREEN_UV - 0.5) / SCREEN_PIXEL_SIZE + cam_offset;
	float drift = TIME * wind_speed;
	float f1 = texture(fog_tex, px / 1400.0 + drift * vec2(0.011, 0.004)).r;
	float f2 = texture(fog_tex, px / 620.0 + drift * vec2(0.031, 0.010)).r;
	float fog = smoothstep(0.34, 0.86, f1 * 0.68 + f2 * 0.32);
	vec3 fog_col = mix(air_tint, vec3(0.79, 0.73, 0.67), dn);
	// Let lamp highlights and safety cues cut through the haze.
	float haze = fog * fog_amount * (1.0 - 0.52 * dn) * (1.0 - 0.67 * smoothstep(0.19, 0.61, l));
	// Slow dark adaptation near the avatar, even when the camera is pinned at
	// a map border. Preserve lamp whites, occluding silhouettes and the night grade.
	vec2 eye = (SCREEN_UV - eye_uv) / SCREEN_PIXEL_SIZE / vec2(440.0, 285.0);
	float adaptation = eye_gain * (1.0 - smoothstep(0.15, 1.15, length(eye))) * (1.0 - dn);
	float mids = smoothstep(0.028, 0.16, l) * (1.0 - smoothstep(0.20, 0.64, l));
	c += vec3(0.063, 0.075, 0.069) * adaptation * mids;
	c = mix(c, fog_col, haze * (1.0 - adaptation * 0.48));

	// 天亮：曝光抬升 + 天光。上方（北 / 远处楼际线）抬得更多，像光从楼顶漏下来。
	float sky = 1.0 - smoothstep(dawn_sky, 0.95, SCREEN_UV.y);
	c *= 1.0 + dn * dawn_gain * (0.42 + 0.58 * sky);
	c += dawn_tint * dn * (0.03 + 0.12 * sky);
	// 东天际线：贴着楼顶的一条暖边（黎明前最亮的那 10 分钟）
	c += dawn_tint * dn * (1.0 - smoothstep(0.0, 0.30, SCREEN_UV.y)) * 0.14;

	vec2 uv = SCREEN_UV - 0.5;
	// Normalize in screen space so both side routes stay visible at ultrawide aspect ratios.
	uv *= vec2(1.0, 0.85);
	float r = length(uv);
	// 暗角随天亮松开
	c *= mix(1.0 - vignette * (1.0 - 0.55 * dn), 1.0, 1.0 - smoothstep(0.30, 0.68, r));

	// 失温：屏幕边缘结霜（天亮化霜 —— 但你还是得回锅炉房）
	float fr = smoothstep(0.51 - frost * 0.16, 0.70, r + (f2 - 0.5) * 0.10) * frost * (1.0 - 0.9 * dn);
	c = mix(c, vec3(0.78, 0.88, 0.96), fr * 0.55);
	// 警报：红边脉冲
	float al = alarm * (0.6 + 0.4 * sin(TIME * 9.0)) * smoothstep(0.31, 0.63, r);
	c = mix(c, vec3(0.75, 0.12, 0.14), al * 0.45);

	// A stable, fine print texture instead of frame-to-frame white noise.
	c += (hash(floor(FRAGCOORD.xy)) - 0.5) * grain * (1.0 - 0.35 * dn);
	COLOR = vec4(c, 1.0);
}

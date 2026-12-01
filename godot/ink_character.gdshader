shader_type canvas_item;

// 《归鞘》唐宋古画工笔人物着色器 3.2：
// 去掉硬黑外框！让半透松烟花青/古沉木水墨部件细腻吃进纸纹颗粒并与古宣自然融合
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 aura_color : source_color = vec4(0.86, 0.18, 0.16, 1.0);
uniform float aura_strength : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mult : hint_range(0.0, 1.0) = 1.0;
uniform float sumi_grade : hint_range(0.0, 1.0) = 0.25;
uniform float brush_edge : hint_range(0.0, 1.0) = 0.14;
uniform float jimo_pool : hint_range(0.0, 1.0) = 0.0;
uniform float slice_dissolve : hint_range(0.0, 1.0) = 0.0;
uniform float slice_angle : hint_range(-3.1416, 3.1416) = -0.24;
uniform vec2 slice_origin = vec2(0.0, 0.0);
uniform bool web_fast_mode = false;

varying vec2 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	vec4 tex;
	if (web_fast_mode) {
		tex = texture(TEXTURE, UV);
	} else {
		vec2 jitter = vec2(
			noise2d(world_pos * 0.12 + vec2(1.7, 3.1)) - 0.5,
			noise2d(world_pos * 0.12 + vec2(5.2, 8.4)) - 0.5
		) * TEXTURE_PIXEL_SIZE * (0.55 * brush_edge);
		tex = texture(TEXTURE, clamp(UV + jitter, vec2(0.0), vec2(1.0)));
	}
	if (tex.a < 0.02) {
		discard;
	}

	float cyan_slash = smoothstep(0.55, 0.78, min(tex.g, tex.b)) * smoothstep(0.65, 0.35, tex.r);

	// 1. 保留工笔淡彩（松烟花青/沉香木/枯赭竹黄/古印朱砂）并叠入暖古宣纸肌理
	float chroma = max(tex.r, max(tex.g, tex.b)) - min(tex.r, min(tex.g, tex.b));
	float pigment_lock = smoothstep(0.05, 0.22, chroma);
	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 warm_ink = mix(vec3(0.095, 0.082, 0.068), vec3(0.92, 0.88, 0.79), smoothstep(0.04, 0.96, lum));
	vec3 body_col = mix(tex.rgb, warm_ink, sumi_grade * 0.36 * (1.0 - pigment_lock * 0.88));
	float paper_tooth = 0.5;
	if (!web_fast_mode) {
		paper_tooth = noise2d(world_pos * 0.34 + vec2(0.0, world_pos.x * 0.07));
		// 古画水墨在亮调与中调略透暖宣纤维质感，并带世界空间折痕咬色
		float crease_dist = abs(mod(world_pos.x + 560.0, 1120.0) - 560.0);
		float crease_bite = (1.0 - smoothstep(0.0, 7.0, crease_dist)) * (0.45 + 0.55 * paper_tooth);
		body_col *= mix(1.0, mix(0.92, 1.04, paper_tooth), 0.75);
		body_col = mix(body_col, body_col * vec3(1.02, 0.985, 0.93), 0.42);
		body_col = mix(body_col, vec3(0.86, 0.82, 0.74), crease_bite * 0.14);
	}

	vec3 slash_target = mix(vec3(0.92, 0.90, 0.85), aura_color.rgb, clamp(aura_strength * 0.84, 0.0, 1.0));
	vec3 col = mix(body_col, slash_target, cyan_slash);

	// 2. 柔化外缘水墨微渗（Web 快速模式跳过 4 向邻域采样，保留光环与受击白闪）
	float inner_rim = 0.0;
	if (!web_fast_mode) {
		vec2 px = TEXTURE_PIXEL_SIZE * 1.4;
		inner_rim = 1.0 - (
			step(0.12, texture(TEXTURE, UV + vec2(px.x, 0.0)).a) *
			step(0.12, texture(TEXTURE, UV - vec2(px.x, 0.0)).a) *
			step(0.12, texture(TEXTURE, UV + vec2(0.0, px.y)).a) *
			step(0.12, texture(TEXTURE, UV - vec2(0.0, px.y)).a)
		);
		col = mix(col, mix(col * 0.88, vec3(0.14, 0.11, 0.08), 0.22), inner_rim * (0.12 + 0.10 * paper_tooth));
		if (jimo_pool > 0.01) {
			col = mix(col, col * 0.84, inner_rim * jimo_pool);
		}
	}

	if (aura_strength > 0.01) {
		float rim_mask = web_fast_mode ? 0.5 : (inner_rim * mix(0.72, 1.0, paper_tooth));
		col = mix(col, aura_color.rgb, aura_strength * (0.08 + rim_mask * 0.56));
	}

	// 3. 宣纸纤维轻微透底调制 Alpha（破除贴纸实心边界）
	col = mix(col, vec3(0.98, 0.97, 0.94), hit_flash);
	float edge_bleed = web_fast_mode ? 1.0 : mix(1.0, mix(0.84, 1.0, paper_tooth), inner_rim * 0.55);
	float out_alpha = tex.a * alpha_mult * edge_bleed;

	if (slice_dissolve > 0.001) {
		vec2 rel = world_pos - slice_origin;
		vec2 dir_s = vec2(cos(slice_angle), sin(slice_angle));
		vec2 nrm_s = vec2(-dir_s.y, dir_s.x);
		float cut_signed = dot(rel, nrm_s);
		float cut_dist = abs(cut_signed);
		float side_sign = cut_signed >= 0.0 ? 1.0 : -1.0;
		float wisp_noise = noise2d(world_pos * 0.20 + dir_s * (slice_dissolve * 18.0) + vec2(0.0, side_sign * 3.1));
		float erode_front = slice_dissolve * 34.0 + wisp_noise * 14.0;
		float slice_band = smoothstep(erode_front - 10.0, erode_front + 6.0, cut_dist);
		float fade_rest = clamp(1.0 - slice_dissolve * 1.15, 0.0, 1.0);
		float ember_edge = (1.0 - slice_band) * smoothstep(erode_front - 14.0, erode_front - 1.0, cut_dist);
		col = mix(col, mix(vec3(0.06, 0.06, 0.07), vec3(0.54, 0.17, 0.13), wisp_noise), ember_edge * 0.85);
		out_alpha *= mix(0.0, fade_rest, clamp(slice_band * 0.85 + fade_rest * 0.25, 0.0, 1.0));
		out_alpha *= clamp(1.0 - smoothstep(0.55, 1.0, slice_dissolve), 0.0, 1.0);
	}

	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), clamp(out_alpha, 0.0, 1.0));
}

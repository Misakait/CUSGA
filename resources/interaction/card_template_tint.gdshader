// 圆角模板只负责形状；独立替换边框与浅色插画区，避免整卡乘色后中央也变成深色。
shader_type canvas_item;

uniform vec4 template_tint : source_color = vec4(1.0);
uniform bool restoring = false;
varying vec4 card_modulate;

void vertex() {
	card_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 tint = template_tint.rgb;
	if (restoring) {
		tint = mix(tint, vec3(0.62, 0.68, 0.60), 0.68);
	}
	vec3 paper = mix(vec3(1.0, 0.99, 0.87), tint, 0.12);
	// 原稿浅色中央与绿色边框分别着色，保留连续圆角、单条上沿亮边和外侧阴影。
	bool is_paper = tex.r > 0.80 && tex.g > 0.88 && tex.b > 0.55;
	vec3 ink = is_paper ? paper : clamp(tint * (tex.g / (206.0 / 255.0)), vec3(0.0), vec3(1.0));
	COLOR = vec4(ink, tex.a * template_tint.a) * card_modulate;
}

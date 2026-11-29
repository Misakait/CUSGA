// 保留现有卡牌模板的边框、明暗与像素轮廓，只替换模板的底色。
shader_type canvas_item;

uniform vec4 template_tint : source_color = vec4(1.0);
varying vec4 card_modulate;

void vertex() {
	card_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float brightness = max(max(tex.r, tex.g), tex.b);
	COLOR = vec4(vec3(brightness) * template_tint.rgb, tex.a * template_tint.a) * card_modulate;
}

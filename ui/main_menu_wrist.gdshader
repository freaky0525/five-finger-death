shader_type canvas_item;

uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float fade_end = 0.09;
uniform float softness = 0.0;
uniform float silhouette = 0.0;

void fragment() {
	vec4 color = texture(TEXTURE, UV);
	if (softness > 0.0) {
		float a = color.a;
		a += texture(TEXTURE, UV + vec2(softness, 0.0)).a;
		a += texture(TEXTURE, UV + vec2(-softness, 0.0)).a;
		a += texture(TEXTURE, UV + vec2(0.0, softness)).a;
		a += texture(TEXTURE, UV + vec2(0.0, -softness)).a;
		a += texture(TEXTURE, UV + vec2(softness, softness)).a;
		a += texture(TEXTURE, UV + vec2(-softness, softness)).a;
		a += texture(TEXTURE, UV + vec2(softness, -softness)).a;
		a += texture(TEXTURE, UV + vec2(-softness, -softness)).a;
		color.a = a / 9.0;
	}
	float wrist = smoothstep(0.0, fade_end, UV.x);
	vec3 rgb = color.rgb * tint.rgb;
	float alpha = color.a * wrist * tint.a;
	if (silhouette > 0.0) {
		rgb = vec3(0.0);
		alpha *= silhouette;
	}
	COLOR = vec4(rgb, alpha);
}

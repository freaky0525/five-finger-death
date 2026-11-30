shader_type canvas_item;

uniform vec4 paper_color : source_color = vec4(0.89, 0.86, 0.78, 1.0);
uniform vec4 stain_color : source_color = vec4(0.5, 0.36, 0.2, 1.0);
uniform vec4 rule_color : source_color = vec4(0.34, 0.44, 0.6, 0.3);
uniform vec4 margin_color : source_color = vec4(0.68, 0.07, 0.07, 0.55);
uniform vec2 size_px = vec2(700.0, 990.0);
uniform float rule_top = 196.0;
uniform float rule_spacing = 64.0;
uniform float margin_x = 80.0;
uniform float grain : hint_range(0.0, 0.3) = 0.08;
uniform float stains : hint_range(0.0, 1.0) = 0.4;
uniform float edge_shade : hint_range(0.0, 1.0) = 0.3;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		v += noise(p) * amp;
		p = p * 2.03 + 11.7;
		amp *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 px = UV * size_px;
	vec3 col = paper_color.rgb;
	float fiber = noise(px * vec2(0.8, 0.22)) * 0.6 + noise(px * 1.9) * 0.4;
	col *= 1.0 - grain * (1.0 - fiber);
	float blot = fbm(UV * vec2(2.6, 3.4) + vec2(4.1, 9.7));
	col = mix(col, stain_color.rgb, smoothstep(0.56, 0.8, blot) * stains * 0.5);
	if (px.y > rule_top - rule_spacing * 0.5) {
		float d = abs(fract((px.y - rule_top) / rule_spacing + 0.5) - 0.5) * rule_spacing;
		col = mix(col, rule_color.rgb, (1.0 - smoothstep(0.5, 1.5, d)) * rule_color.a);
	}
	col = mix(col, margin_color.rgb, (1.0 - smoothstep(0.8, 2.0, abs(px.x - margin_x))) * margin_color.a);
	vec2 edge = min(px, size_px - px);
	col *= 1.0 - edge_shade * (1.0 - smoothstep(0.0, 60.0, min(edge.x, edge.y)));
	COLOR = vec4(col, 1.0);
}

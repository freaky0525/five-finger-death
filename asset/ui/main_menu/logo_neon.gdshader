shader_type canvas_item;

// Keeps the red paint and black ink. Only the transparent margin glows.
uniform vec3 glow_color : source_color = vec3(1.0, 0.02, 0.05);
uniform vec3 hot_color : source_color = vec3(1.0, 0.35, 0.28);
uniform float glow_radius : hint_range(0.0, 0.12) = 0.034;
uniform float intensity : hint_range(0.0, 4.0) = 2.4;
uniform float flicker : hint_range(0.0, 1.0) = 0.35;
uniform float breathe_speed : hint_range(0.5, 14.0) = 6.5;
uniform float tex_aspect = 1.441;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	float glow = 0.0;
	float weight = 0.0;
	for (int ring = 1; ring <= 3; ring++) {
		float rad = glow_radius * float(ring) * 0.7;
		float w = 1.0 / float(ring);
		for (int i = 0; i < 10; i++) {
			float ang = float(i) * TAU / 10.0;
			vec2 offset = vec2(cos(ang) / tex_aspect, sin(ang)) * rad;
			glow += texture(TEXTURE, UV + offset).a * w;
			weight += w;
		}
	}
	glow /= max(weight, 0.001);

	float max_omega = breathe_speed * 0.8;
	float phase = max_omega * (
		0.55 * TIME
		- 0.22 / 0.31 * cos(TIME * 0.31)
		- 0.15 / 0.17 * cos(TIME * 0.17 + 2.1)
		- 0.08 / 0.07 * cos(TIME * 0.07 + 4.0)
	);
	float breathe = 0.62 + 0.38 * sin(phase);
	float tick = floor(TIME * 8.0);
	float blink = 1.0;
	if (hash(tick) > 0.82) {
		blink = mix(0.6, 1.12, hash(tick + 4.2));
	}
	float lamp = breathe * mix(1.0, blink, flicker);

	float red_paint = smoothstep(0.18, 0.5, src.r) * src.a;
	float halo = glow * (1.0 - src.a);
	float rim = clamp(glow * 2.2 - 0.45, 0.0, 1.0) * (1.0 - src.a);
	vec3 rgb = src.rgb;
	rgb += glow_color * red_paint * 0.55 * lamp;
	rgb += glow_color * halo * intensity * lamp;
	rgb += hot_color * rim * lamp;
	float alpha = max(src.a, clamp(halo * intensity * 0.9, 0.0, 1.0));
	COLOR = vec4(rgb, alpha);
}

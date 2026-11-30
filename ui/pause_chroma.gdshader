shader_type canvas_item;

uniform float cutoff : hint_range(0.0, 1.0) = 0.14;
uniform float softness : hint_range(0.0, 0.2) = 0.05;
// 1 = also key out the grey torn-paper flaps (low saturation), leaving only the skin.
uniform float paper_cut : hint_range(0.0, 1.0) = 0.0;

float key(vec4 color) {
	float luma = (color.r + color.g + color.b) / 3.0;
	float low = cutoff + 0.04 * paper_cut;
	float alpha = smoothstep(low, low + softness, luma);
	if (paper_cut > 0.0) {
		float hi = max(color.r, max(color.g, color.b));
		float lo = min(color.r, min(color.g, color.b));
		float sat = (hi - lo) / max(hi, 0.0001);
		// Nail highlights are brighter and slightly more saturated than the paper, so bright pixels get a lower bar.
		float bar = mix(0.2, 0.09, smoothstep(0.55, 0.9, hi));
		alpha *= mix(1.0, smoothstep(bar - 0.03, bar + 0.03, sat), paper_cut);
	}
	return alpha * color.a;
}

void fragment() {
	vec4 color = texture(TEXTURE, UV);
	float alpha = key(color);
	if (paper_cut > 0.0) {
		// Once the hand fills the screen, dark creases and nail glints would show the world through the skin.
		// Fill any pixel that has skin on both sides of it.
		vec2 px = TEXTURE_PIXEL_SIZE * 3.0;
		vec2 dg = vec2(px.x, -px.y);
		float across = key(texture(TEXTURE, UV + vec2(px.x, 0.0))) * key(texture(TEXTURE, UV - vec2(px.x, 0.0)));
		float along = key(texture(TEXTURE, UV + vec2(0.0, px.y))) * key(texture(TEXTURE, UV - vec2(0.0, px.y)));
		float diag_a = key(texture(TEXTURE, UV + px)) * key(texture(TEXTURE, UV - px));
		float diag_b = key(texture(TEXTURE, UV + dg)) * key(texture(TEXTURE, UV - dg));
		alpha = max(alpha, max(max(across, along), max(diag_a, diag_b)) * paper_cut);
	}
	COLOR = vec4(color.rgb, alpha);
}

shader_type canvas_item;

// Camera at the origin, turning around the Y axis.
// The frozen game frame hangs in front (z = -1), the paper hangs behind (z = +paper_dist),
// everything else is black void.
uniform sampler2D game_tex : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D paper_tex : hint_default_black, filter_linear, repeat_disable;
uniform float yaw = 0.0;
uniform float roll = 0.0;
uniform float fov_y = 1.047;
uniform float aspect = 1.7777778;
uniform vec2 plane_half = vec2(1.0264, 0.5774);
uniform float paper_dist = 1.0;
uniform vec2 paper_center = vec2(0.0, 0.0);
uniform vec2 paper_size = vec2(0.75, 1.06);
uniform float blur = 0.0;
uniform float side_light : hint_range(0.0, 1.0) = 0.55;
uniform float game_desaturate : hint_range(0.0, 1.0) = 0.0;
uniform vec2 shake = vec2(0.0, 0.0);

bool inside(vec2 uv) {
	return uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0;
}

vec3 look(vec3 ray, float angle) {
	float ca = cos(angle);
	float sa = sin(angle);
	vec3 dir = vec3(ray.x * ca + ray.z * sa, ray.y, ray.z * ca - ray.x * sa);
	if (dir.z < -0.0001) {
		vec2 hit = dir.xy / -dir.z;
		vec2 uv = vec2(0.5 + hit.x / (2.0 * plane_half.x), 0.5 - hit.y / (2.0 * plane_half.y));
		if (inside(uv)) {
			vec3 c = textureLod(game_tex, uv, 0.0).rgb;
			float g = dot(c, vec3(0.299, 0.587, 0.114));
			c = mix(c, vec3(g), game_desaturate);
			return c * mix(1.0 - side_light, 1.0, clamp(ca, 0.0, 1.0));
		}
	} else if (dir.z > 0.0001) {
		vec2 hit = dir.xy * (paper_dist / dir.z);
		vec2 uv = vec2(0.5 - (hit.x - paper_center.x) / paper_size.x, 0.5 - (hit.y - paper_center.y) / paper_size.y);
		if (inside(uv)) {
			vec3 c = textureLod(paper_tex, uv, 0.0).rgb;
			return c * mix(1.0 - side_light, 1.0, clamp(-ca, 0.0, 1.0));
		}
	}
	return vec3(0.0);
}

void fragment() {
	float jolt = max(abs(shake.x), abs(shake.y));
	vec2 ndc = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0) * (1.0 - jolt) + shake;
	float th = tan(fov_y * 0.5);
	vec3 ray = vec3(ndc.x * th * aspect, ndc.y * th, -1.0);
	float cr = cos(roll);
	float sr = sin(roll);
	ray.xy = vec2(ray.x * cr - ray.y * sr, ray.x * sr + ray.y * cr);

	vec3 col = vec3(0.0);
	if (blur > 0.0005) {
		for (int i = 0; i < 8; i++) {
			col += look(ray, yaw + blur * (float(i) / 7.0 - 0.5));
		}
		col /= 8.0;
	} else {
		col = look(ray, yaw);
	}
	COLOR = vec4(col, 1.0);
}

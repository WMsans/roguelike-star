shader_type canvas_item;

// Oil surface coating: dark slick coat with a slow warm-amber specular shimmer.
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float a = texture(TEXTURE, UV).a;
	if (a < 0.5 || amount <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec2 cell = floor(UV / TEXTURE_PIXEL_SIZE);
		float sheen = step(0.84, fract((cell.x + cell.y * 0.7) * 0.08 - TIME * 0.4));
		vec3 dark_col = vec3(0.11, 0.08, 0.04);
		vec3 amber_col = vec3(0.69, 0.54, 0.235);
		vec3 col = mix(dark_col, amber_col, sheen);
		float out_a = (0.42 + sheen * 0.22) * amount;
		COLOR = vec4(col, out_a);
	}
}

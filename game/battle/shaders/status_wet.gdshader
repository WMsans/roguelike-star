shader_type canvas_item;

// Wet surface coating: cool blue translucent water glaze + sweeping diagonal wet highlight.
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float a = texture(TEXTURE, UV).a;
	if (a < 0.5 || amount <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec2 cell = floor(UV / TEXTURE_PIXEL_SIZE);
		float sheen = step(0.86, fract((cell.x - cell.y) * 0.09 - TIME * 0.65));
		vec3 base_col = vec3(0.247, 0.498, 0.878);
		vec3 glint_col = vec3(0.68, 0.86, 1.0);
		vec3 col = mix(base_col, glint_col, sheen);
		float out_a = (0.28 + sheen * 0.34) * amount;
		COLOR = vec4(col, out_a);
	}
}

shader_type canvas_item;

// Block surface coating: crisp 1-px metallic silver-white inner silhouette rim with subtle glint.
uniform float amount : hint_range(0.0, 1.0) = 0.0;

float sample_alpha(sampler2D tex, vec2 uv) {
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		return 0.0;
	}
	return texture(tex, uv).a;
}

void fragment() {
	float a = texture(TEXTURE, UV).a;
	if (a < 0.5 || amount <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float edge = 0.0;
		if (sample_alpha(TEXTURE, UV + vec2(px.x, 0.0)) < 0.5
				|| sample_alpha(TEXTURE, UV - vec2(px.x, 0.0)) < 0.5
				|| sample_alpha(TEXTURE, UV + vec2(0.0, px.y)) < 0.5
				|| sample_alpha(TEXTURE, UV - vec2(0.0, px.y)) < 0.5) {
			edge = 1.0;
		}
		vec2 cell = floor(UV / px);
		float glint = step(0.85, fract((cell.x - cell.y) * 0.1 - TIME * 0.7));
		vec3 col = mix(vec3(0.79, 0.80, 0.84), vec3(1.0, 1.0, 1.0), glint);
		float out_a = mix(0.08 + glint * 0.1, 0.9, edge) * amount;
		COLOR = vec4(col, out_a);
	}
}

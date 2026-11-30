shader_type canvas_item;

// Freeze surface coating: crisp 1-px icy-white inner silhouette rim + pale-blue frost glaze.
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float a = texture(TEXTURE, UV).a;
	if (a < 0.5 || amount <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE;
		vec2 u_r = UV + vec2(px.x, 0.0);
		vec2 u_l = UV - vec2(px.x, 0.0);
		vec2 u_d = UV + vec2(0.0, px.y);
		vec2 u_u = UV - vec2(0.0, px.y);
		float a_r = (u_r.x > 1.0) ? 0.0 : texture(TEXTURE, u_r).a;
		float a_l = (u_l.x < 0.0) ? 0.0 : texture(TEXTURE, u_l).a;
		float a_d = (u_d.y > 1.0) ? 0.0 : texture(TEXTURE, u_d).a;
		float a_u = (u_u.y < 0.0) ? 0.0 : texture(TEXTURE, u_u).a;
		float edge = (a_r < 0.5 || a_l < 0.5 || a_d < 0.5 || a_u < 0.5) ? 1.0 : 0.0;
		// Subtle diagonal frost crystal glint across opaque pixels.
		vec2 cell = floor(UV / px);
		float band = step(0.84, fract((cell.x + cell.y) * 0.11 - TIME * 0.35));
		vec3 rim_col = vec3(0.86, 0.98, 1.0);
		vec3 glaze_col = mix(vec3(0.55, 0.85, 1.0), vec3(0.92, 0.99, 1.0), band * 0.5);
		vec3 col = mix(glaze_col, rim_col, edge);
		float out_a = mix(0.32 + band * 0.12, 0.88, edge) * amount;
		COLOR = vec4(col, out_a);
	}
}

shader_type canvas_item;

// Block surface coating: crisp 1-px metallic silver-white inner silhouette rim with subtle glint.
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
		vec2 cell = floor(UV / px);
		float glint = step(0.85, fract((cell.x - cell.y) * 0.1 - TIME * 0.7));
		vec3 col = mix(vec3(0.79, 0.80, 0.84), vec3(1.0, 1.0, 1.0), glint);
		float out_a = mix(0.08 + glint * 0.1, 0.9, edge) * amount;
		COLOR = vec4(col, out_a);
	}
}

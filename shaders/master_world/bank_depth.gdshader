shader_type spatial;
render_mode cull_disabled;

uniform sampler2D paint : source_color, filter_linear, repeat_disable;
uniform bool atlas = false;

void vertex() {
	// A2 has an orthographic camera. Recede along its view ray without
	// moving the painted silhouette or changing the original lighting normal.
	float rise = atlas ? UV2.x : (VERTEX.y + 0.5) * length(MODEL_MATRIX[1].xyz);
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// Supports start 16 mm above land. Keep 3 mm of clearance plus a
	// slight relief so the cutouts stay above the ground but below paws.
	float stone = atlas ? UV2.y : 1.0;
	eye.z -= (rise * 0.997 + stone * 0.013) / max(INV_VIEW_MATRIX[2].y, 0.1);
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	vec4 texel = texture(paint, UV);
	if (texel.a < 0.36) {
		discard;
	}
	ALBEDO = texel.rgb;
}

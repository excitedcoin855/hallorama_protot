shader_type spatial;

uniform sampler2D albedo_high : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D albedo_ps2 : source_color, filter_nearest;
uniform sampler2D normal_map : hint_normal;
uniform sampler2D roughness_map : hint_default_white;
uniform vec4 tint_color : source_color = vec4(1.0);
uniform bool use_ps2_mode = false;
uniform bool use_flat_mode = false;
uniform bool use_pbr_maps = false;
uniform float vertex_snap_res = 160.0;
uniform float color_depth = 32.0;
uniform float roughness_override = 0.65;

void vertex() {
	if (use_ps2_mode) {
		vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		vec4 clip_pos = PROJECTION_MATRIX * view_pos;
		if (abs(clip_pos.w) > 0.0001) {
			vec2 ndc = clip_pos.xy / clip_pos.w;
			float grid = max(vertex_snap_res, 16.0);
			ndc = floor(ndc * grid + 0.5) / grid;
			clip_pos.xy = ndc * clip_pos.w;
			vec4 snapped_view = INV_PROJECTION_MATRIX * clip_pos;
			vec4 snapped_local = inverse(MODELVIEW_MATRIX) * snapped_view;
			VERTEX = snapped_local.xyz;
		}
	}
}

void fragment() {
	if (use_flat_mode) {
		vec4 col = tint_color;
		float steps = max(color_depth, 2.0);
		col.rgb = floor(col.rgb * steps) / steps;
		ALBEDO = col.rgb;
		ROUGHNESS = 1.0;
		METALLIC = 0.0;
	} else if (use_ps2_mode) {
		vec4 col = texture(albedo_ps2, UV) * tint_color;
		float steps = max(color_depth, 2.0);
		col.rgb = floor(col.rgb * steps) / steps;
		ALBEDO = col.rgb;
		ROUGHNESS = 1.0;
		METALLIC = 0.0;
	} else {
		vec4 col = texture(albedo_high, UV) * tint_color;
		ALBEDO = col.rgb;
		if (use_pbr_maps) {
			NORMAL_MAP = texture(normal_map, UV).rgb;
			ROUGHNESS = texture(roughness_map, UV).r;
		} else {
			ROUGHNESS = roughness_override;
		}
	}
}

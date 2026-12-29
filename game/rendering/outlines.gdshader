shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix;

global uniform float no_outlines_roughness_sentinel;

uniform sampler2D DEPTH_TEXTURE : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_nearest, source_color, repeat_disable;
uniform sampler2D NORMAL_TEXTURE : hint_normal_roughness_texture, filter_nearest, repeat_disable;

uniform bool highlights_enabled = true;
uniform vec3 highlight_color : source_color = vec3(1.0);
uniform float highlight_strength : hint_range(0.0, 1.0, 0.01) = 0.1;
uniform float highlight_depth_threshold : hint_range(0.0, 1.0, 0.01) = 0.25;
uniform float highlight_facing_threshold : hint_range(0.0, 1.0, 0.01) = 0.5;
uniform float highlight_facing_scale : hint_range(0.0, 4.0, 0.01) = 2.0;
uniform float highlight_convex_threshold : hint_range(0.0, 1.0, 0.01) = 0.1;
uniform float highlight_convex_feather : hint_range(0.0, 0.5, 0.005) = 0.0;
uniform float highlight_concave_threshold : hint_range(0.0, 1.0, 0.01) = 0.01;
uniform float highlight_concave_depth_threshold : hint_range(0.0, 1.0, 0.01) = 0.5;

uniform bool shadows_enabled = true;
uniform vec3 shadow_color : source_color = vec3(0.0);
uniform float shadow_strength : hint_range(0.0, 1.0, 0.01) = 0.4;

uniform bool silhouettes_enabled = true;
uniform vec3 silhouette_color : source_color = vec3(1.0);
uniform float silhouette_strength : hint_range(0.0, 1.0, 0.01) = 0.1;

float get_depth(vec2 screen_uv, sampler2D depth_texture, mat4 inv_projection_matrix) {
	float raw_depth = texture(depth_texture, screen_uv)[0];
	vec3 normalized_device_coordinates = vec3(screen_uv * 2.0 - 1.0, raw_depth);
	vec4 view_space = inv_projection_matrix * vec4(normalized_device_coordinates, 1.0);
	view_space.xyz /= view_space.w;
	return -view_space.z;
}

vec3 get_view_position(vec2 screen_uv, sampler2D depth_texture, mat4 inv_projection_matrix) {
	float raw_depth = texture(depth_texture, screen_uv)[0];
	vec3 normalized_device_coordinates = vec3(
		screen_uv * 2.0 - 1.0,
		raw_depth
	);
	vec4 view_space = inv_projection_matrix * vec4(
		normalized_device_coordinates,
		1.0
	);
	view_space.xyz /= view_space.w;
	return view_space.xyz;
}

float normal_indicator(vec3 normal_edge_bias, vec3 base_normal, vec3 neighbor_normal, float depth_delta) {
	float crease = 1.0 - clamp(dot(base_normal, neighbor_normal), 0.0, 1.0);
	float crease_amount = smoothstep(0.08, 0.25, crease);
	float facing = dot(base_normal - neighbor_normal, normal_edge_bias);
	float facing_amount = smoothstep(0.02, 0.08, facing);
	float farther_pixel = step(-0.0025, depth_delta);

	return crease_amount * facing_amount * farther_pixel;
}

vec3 overlay_blend(vec3 base, vec3 blend) {
	vec3 lower_than = 2.0 * base * blend;
	vec3 greater_than = 1.0 - 2.0 * (1.0 - base) * (1.0 - blend);
	return mix(lower_than, greater_than, step(0.5, base));
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec4 normal_sample = texture(NORMAL_TEXTURE, SCREEN_UV);
	float roughness = normal_sample.a;

	if (abs(roughness - no_outlines_roughness_sentinel) <= 1.0 / 255.0) {
		discard;
	}

	vec2 texel_size = vec2(1.0 / VIEWPORT_SIZE.xy);
	vec4 screen_sample = texture(SCREEN_TEXTURE, SCREEN_UV);
	float opaque_mask = step(0.99, screen_sample.a);

	vec2 offset_up = vec2(0.0, -1.0) * texel_size;
	vec2 offset_right = vec2(1.0, 0.0) * texel_size;
	vec2 offset_down = vec2(0.0, 1.0) * texel_size;
	vec2 offset_left = vec2(-1.0, 0.0) * texel_size;

	float depth = 0.0;
	float depth_up = 0.0;
	float depth_right = 0.0;
	float depth_down = 0.0;
	float depth_left = 0.0;
	float depth_difference = 0.0;

	if (shadows_enabled || highlights_enabled || silhouettes_enabled) {
		depth = get_depth(SCREEN_UV, DEPTH_TEXTURE, INV_PROJECTION_MATRIX);
		depth_up = get_depth(SCREEN_UV + offset_up, DEPTH_TEXTURE, INV_PROJECTION_MATRIX);
		depth_right = get_depth(SCREEN_UV + offset_right, DEPTH_TEXTURE, INV_PROJECTION_MATRIX);
		depth_down = get_depth(SCREEN_UV + offset_down, DEPTH_TEXTURE, INV_PROJECTION_MATRIX);
		depth_left = get_depth(SCREEN_UV + offset_left, DEPTH_TEXTURE, INV_PROJECTION_MATRIX);
	}

	if (shadows_enabled) {
		depth_difference += clamp(depth_up - depth, 0.0, 1.0);
		depth_difference += clamp(depth_down - depth, 0.0, 1.0);
		depth_difference += clamp(depth_right - depth, 0.0, 1.0);
		depth_difference += clamp(depth_left - depth, 0.0, 1.0);
		depth_difference = smoothstep(0.2, 0.3, depth_difference);
	}

	vec3 normal_up = vec3(0.0);
	vec3 normal_right = vec3(0.0);
	vec3 normal_down = vec3(0.0);
	vec3 normal_left = vec3(0.0);
	vec3 normal_edge_bias = vec3(1.0, 1.0, 1.0);

	if (highlights_enabled || silhouettes_enabled) {
		normal_up = texture(NORMAL_TEXTURE, SCREEN_UV + offset_up).rgb * 2.0 - 1.0;
		normal_right = texture(NORMAL_TEXTURE, SCREEN_UV + offset_right).rgb * 2.0 - 1.0;
		normal_down = texture(NORMAL_TEXTURE, SCREEN_UV + offset_down).rgb * 2.0 - 1.0;
		normal_left = texture(NORMAL_TEXTURE, SCREEN_UV + offset_left).rgb * 2.0 - 1.0;
	}

	float normal_difference = 0.0;

	if (highlights_enabled) {
		vec3 normal = normal_sample.rgb * 2.0 - 1.0;
		vec3 view_positions[9];
		vec3 neighbor_normals[9];
		float convexity[9];

		for (int i = 0; i < 9; i++) {
			vec2 offset = vec2(ivec2(i % 3 - 1, i / 3 - 1));
			vec2 neighbor_uv = SCREEN_UV + offset * texel_size;

			view_positions[i] = get_view_position(
				neighbor_uv,
				DEPTH_TEXTURE,
				INV_PROJECTION_MATRIX
			);
			
			neighbor_normals[i] = (
				texture(NORMAL_TEXTURE, neighbor_uv).rgb * 2.0 - 1.0
			);
		}

		float facing_difference = 1.0 - neighbor_normals[4].z;
		float facing01 = clamp(
			(
				facing_difference
				- highlight_facing_threshold
			)
			/ (
				1.0 - highlight_facing_threshold
			),
			0.0,
			1.0
		);

		float dynamic_depth_threshold = highlight_depth_threshold * (
			facing01 * highlight_facing_scale + 1.0
		);

		float concave = 0.0;

		for (int i = 0; i < 9; i++) {
			vec2 offset = vec2(ivec2(i % 3 - 1, i / 3 - 1));
			vec3 cross_product = cross(
				neighbor_normals[4],
				neighbor_normals[i]
			);

			convexity[i] = dot(cross_product, vec3(offset.yx, 0.0));

			float depth_delta = (
				view_positions[i].z - view_positions[4].z
			);

			concave +=
				step(
					highlight_concave_threshold,
					-convexity[i]
				)
				* step(
					depth_delta,
					highlight_concave_depth_threshold
				);
		}

		float crease = 0.0;

		for (int i = 1; i <= 7; i += 2) {
			float neighbor_bias = i < 4 ? 1e-5 : 0.0;
			bool depth_matches = (
				abs(
					view_positions[i].z
					- view_positions[4].z
				)
				< dynamic_depth_threshold
			);

			bool facing_matches = (
				neighbor_normals[i].z + neighbor_bias
				> neighbor_normals[4].z
			);

			if (!depth_matches || !facing_matches) {
				continue;
			}

			float convex_weight = convexity[i] > highlight_convex_threshold
				? 1.0
				: 0.0;

			if (highlight_convex_feather > 0.0) {
				convex_weight = smoothstep(
					highlight_convex_threshold,
					highlight_convex_threshold
						+ highlight_convex_feather,
					convexity[i]
				);
			}

			crease += convex_weight;
		}

		if (concave > 0.0) {
			crease = 0.0;
		}

		normal_difference = smoothstep(0.2, 0.8, crease);
	}

	float silhouette_difference = 0.0;

	if (silhouettes_enabled) {
		vec3 normal = normal_sample.rgb * 2.0 - 1.0;
		silhouette_difference += normal_indicator(normal_edge_bias, normal, normal_up, depth - depth_up);
	}

	vec3 original_color = screen_sample.rgb;
	vec3 blended_highlight_color = overlay_blend(original_color, highlight_color);
	vec3 final_highlight_color = mix(original_color, blended_highlight_color, highlight_strength);

	vec3 blended_shadow_color = overlay_blend(original_color, shadow_color);
	vec3 final_shadow_color = mix(original_color, blended_shadow_color, shadow_strength);

	vec3 blended_silhouette_color = overlay_blend(original_color, silhouette_color);
	vec3 final_silhouette_color = mix(original_color, blended_silhouette_color, silhouette_strength);

	vec3 final = original_color;

	if (highlights_enabled) {
		final = mix(final, final_highlight_color, normal_difference * opaque_mask);
	}

	if (shadows_enabled) {
		final = mix(final, final_shadow_color, depth_difference * opaque_mask);
	}

	if (silhouettes_enabled) {
		final = mix(final, final_silhouette_color, silhouette_difference * opaque_mask);
	}

	float alpha_mask = (depth_difference * float(shadows_enabled) + normal_difference * float(highlights_enabled) + silhouette_difference * float(silhouettes_enabled)) * opaque_mask;
	float opacity = clamp(alpha_mask * 5.0, 0.0, 1.0);

	if (opacity <= 0.0) {
		discard;
	}

	ALBEDO = mix(original_color, final, opacity);
}

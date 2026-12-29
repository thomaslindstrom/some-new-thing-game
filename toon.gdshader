shader_type spatial;
render_mode diffuse_toon, depth_draw_opaque;

global uniform vec2 wind_offset;
global uniform float wind_speed;

uniform vec4 albedo: source_color = vec4(1.0, 1.0, 1.0, 1.0);

group_uniforms Texture;
uniform sampler2D texture: filter_nearest, source_color;
uniform vec2 texture_uv = vec2(1.0, 1.0);

group_uniforms Snapping;
uniform bool is_vertex_snapping_enabled = false;

group_uniforms Diffuse;
uniform float diffuse_smoothness: hint_range(0.0, 1.0) = 0.05;
uniform float diffuse_steps: hint_range(1.0, 32.0) = 16.0;

group_uniforms Specular;
uniform float specular: hint_range(0.0, 256.0) = 48.0;
uniform float specular_intensity: hint_range(0.0, 1.0) = 0.01;
uniform float specular_smoothness: hint_range(0.0, 1.0) = 0.05;
uniform float specular_steps: hint_range(1.0, 32.0) = 16.0;

group_uniforms Displacement;
uniform bool is_displacement_enabled = false;
uniform sampler2D displacement_texture: source_color;
uniform float displacement_frames_per_second: hint_range(1.0, 60.0) = 24.0;
uniform float displacement_time_affect: hint_range(0.001, 1.0) = 0.03;
uniform float displacement_wind_affect: hint_range(0.001, 1.0) = 0.004;
uniform float displacement_affect: hint_range(0.001, 1.0) = 0.2;

void vertex() {
	if (is_displacement_enabled) {
		float frame_interval = 1.0 / displacement_frames_per_second;
		float frame_number = floor(TIME * displacement_frames_per_second);
		float frame_time = frame_number * frame_interval;
		
		vec4 displacement_world_position = MODEL_MATRIX * vec4(VERTEX, 1.0);
		vec4 displacement_sample = texture(displacement_texture, (displacement_world_position.xz * 0.1) + (wind_offset * displacement_wind_affect) + (vec2(1.0) * frame_time * displacement_time_affect) + vec2(0.3727, 0.8583));
		
		VERTEX.y += displacement_sample.r * displacement_affect;
	}
	
	vec4 world_position = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec4 clip_position = PROJECTION_MATRIX * VIEW_MATRIX * world_position;

	if (is_vertex_snapping_enabled) {
		vec2 pixel_size = 2.0 / VIEWPORT_SIZE;
		vec2 ndc_position = clip_position.xy / clip_position.w;
		vec2 snapped_ndc = round(ndc_position / pixel_size) * pixel_size;

		clip_position.xy += (snapped_ndc - ndc_position) * clip_position.w;
	}

	POSITION = clip_position;
}

void fragment() {
	vec4 texture_color = texture(texture, fract(UV * texture_uv));
	ALBEDO = texture_color.rgb * albedo.rgb;
}

float toon_ramp(float value, float levels, float smoothness) {
	float toon = clamp(value, 0.0, 1.0 - 0.001);

	float step_size = 1.0 / levels;
	float current_step = floor(toon * levels);
	float next_step = min(current_step + 1.0, levels - 1.0);
	float step_position = (toon * levels) - current_step;

	float gradient_width = smoothness * step_size;
	float gradient_start = 0.5 - gradient_width * 0.5;
	float gradient_end = 0.5 + gradient_width * 0.5;
	float blend = smoothstep(gradient_start, gradient_end, step_position);

	float current_value = current_step / clamp(levels - 1.0, 1.0, levels);
	float next_value = next_step / clamp(levels - 1.0, 1.0, levels);

	return mix(current_value, next_value, blend);
}

void light() {
	float normal_dot_light = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);

	DIFFUSE_LIGHT += toon_ramp(normal_dot_light * ATTENUATION, diffuse_steps, diffuse_smoothness) * LIGHT_COLOR / PI;

	vec3 half_vector = normalize(VIEW + LIGHT);
	float ndoth = clamp(dot(NORMAL, half_vector), 0.0, 1.0);
	float current_specular = pow(ndoth, 256.0 - specular);
	float lit = step(0.0, dot(NORMAL, LIGHT));

	SPECULAR_LIGHT += toon_ramp(current_specular * lit * specular_intensity, specular_steps, specular_smoothness) * LIGHT_COLOR * ATTENUATION;
}

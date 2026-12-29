shader_type canvas_item;
render_mode unshaded;

uniform vec2 resolution = vec2(640.0, 320.0);
uniform float overscan = 2.0;
uniform vec2 subpixel_offset = vec2(0.0);

void fragment() {
	vec2 texture_size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 uv = (UV * resolution + vec2(overscan)) / texture_size;

	vec2 box_size = clamp(fwidth(uv) / TEXTURE_PIXEL_SIZE, 1e-5, 1.0);
	vec2 texel = uv / TEXTURE_PIXEL_SIZE - 0.5 * box_size;
	vec2 texel_offset = smoothstep(vec2(1.0) - box_size, vec2(1.0), fract(texel));

	vec2 sample_uv = (floor(texel) + 0.5 + texel_offset) * TEXTURE_PIXEL_SIZE;
	sample_uv += subpixel_offset * TEXTURE_PIXEL_SIZE;

	COLOR = textureGrad(TEXTURE, sample_uv, dFdx(uv), dFdy(uv));
}

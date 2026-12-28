shader_type sky;

uniform sampler2D base_sky : source_color, filter_linear_mipmap;
uniform sampler2D nebula_layer : source_color, filter_linear_mipmap;

uniform float nebula_strength : hint_range(0.0, 2.0) = 0.85;
uniform float yaw_offset : hint_range(-3.14159, 3.14159) = 0.0;

void sky() 
    {vec2 uv = SKY_COORDS;
	uv.x = fract(uv.x + yaw_offset / (2.0 * PI));

	vec3 base_col = texture(base_sky, uv).rgb;
	vec3 nebula_col = texture(nebula_layer, uv).rgb * nebula_strength;

	COLOR = max(base_col, nebula_col);}

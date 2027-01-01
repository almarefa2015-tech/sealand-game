shader_type spatial;
// Re-grades Rodin textures: the baked maps are pale and frosty, so push saturation and contrast.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float sat = 1.75;
uniform float contrast = 1.35;
uniform float darken = 0.78;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * tint.rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, sat);
	c = (c - 0.5) * contrast + 0.5;
	c = clamp(c * darken, 0.0, 1.0);
	ALBEDO = c;
	ROUGHNESS = 0.8;
	METALLIC = 0.0;
	SPECULAR = 0.2;
}

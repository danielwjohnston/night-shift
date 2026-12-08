shader_type canvas_item;
render_mode unshaded;
// Works on the finished picture: neon glow, and an optional old arcade monitor.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float glow = 0.0;
uniform int glow_levels = 5;
uniform bool crt = false;

// Main.gd does the same sum for the mouse, so that clicks land where they look
vec2 bend(vec2 uv) {
	vec2 c = uv * 2.0 - 1.0;
	return c * (1.0 + 0.03 * c.yx * c.yx) * 0.5 + 0.5;
}

vec3 bright(sampler2D picture, vec2 uv, float level) {
	vec3 c = textureLod(picture, uv, level).rgb;
	return c * smoothstep(0.4, 0.95, max(c.r, max(c.g, c.b)));
}

void fragment() {
	vec2 uv = crt ? bend(UV) : UV;
	vec3 colour;
	if (crt) { // the colours part slightly towards the edges
		vec2 apart = (uv - 0.5) * 0.0026;
		colour = vec3(textureLod(screen, uv + apart, 0.0).r, textureLod(screen, uv, 0.0).g, textureLod(screen, uv - apart, 0.0).b);
	} else {
		colour = textureLod(screen, uv, 0.0).rgb;
	}

	if (glow > 0.0) {
		// Smaller and smaller copies of the picture, each one blurrier
		float first = 1.0 + log2(max(1.0, 1.0 / (SCREEN_PIXEL_SIZE.y * 680.0)));
		vec3 light = vec3(0.0);
		float total = 0.0;
		for (int i = 0; i < glow_levels; i++) {
			float level = first + float(i);
			vec2 texel = SCREEN_PIXEL_SIZE * exp2(level);
			vec3 sum = vec3(0.0);
			for (int k = 0; k < 8; k++) {
				float angle = float(k) * PI / 4.0;
				sum += bright(screen, uv + vec2(cos(angle), sin(angle)) * texel * (k % 2 == 0 ? 1.1 : 0.6), level);
			}
			float weight = 1.0 / (1.0 + 0.35 * float(i));
			light += sum / 8.0 * weight;
			total += weight;
		}
		// Only light up what is darker than its surroundings, so bright areas keep their detail
		colour += glow * max(light / total - colour * 0.9, vec3(0.0));
	}

	if (crt) {
		float height = 1.0 / SCREEN_PIXEL_SIZE.y;
		float period = max(3.0, round(height / 240.0));
		colour *= mix(0.74, 1.12, 0.5 + 0.5 * cos(TAU * uv.y * height / period));
		vec2 c = uv * 2.0 - 1.0;
		colour *= 1.0 - 0.32 * dot(c * c, c * c) * 0.5;
		vec2 inside = smoothstep(vec2(0.0), SCREEN_PIXEL_SIZE * 2.0, uv) * smoothstep(vec2(0.0), SCREEN_PIXEL_SIZE * 2.0, 1.0 - uv);
		colour *= inside.x * inside.y;
	}
	COLOR = vec4(colour, 1.0);
}
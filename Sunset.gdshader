shader_type canvas_item;
// The calculator's sunset: sky, stars, striped sun and a neon grid that drives towards you.

const vec2 SIZE = vec2(1100.0, 680.0);
uniform bool reflections = false;
uniform vec2 margin = vec2(0.0); // extra room around the design
uniform vec2 size = vec2(1100.0, 680.0); // the whole window
const float HORIZON = 462.0;
const float SUN_SIZE = 571.0;

vec3 rgb(float r, float g, float b) { return vec3(r, g, b) / 255.0; }
float part(float from, float to, float at) { return clamp((at - from) / (to - from), 0.0, 1.0); }

// 1 inside the band, 0 outside, with a soft edge
float band(float at, float from, float to, float soft) {
	return smoothstep(from - soft, from + soft, at) - smoothstep(to - soft, to + soft, at);
}

uniform float stage = 0.0; // 0 sunset, 1 dusk, 2 midnight, 3 small hours, 4 dawn
uniform float fog = 0.0;
uniform float flash = 0.0; // lightning

// Five heights of sky for each of the five stages
const vec3 SKY[25] = {
	vec3(0.039, 0.012, 0.125), vec3(0.129, 0.039, 0.290), vec3(0.365, 0.078, 0.439), vec3(0.710, 0.145, 0.471), vec3(0.941, 0.322, 0.498),
	vec3(0.024, 0.012, 0.102), vec3(0.075, 0.031, 0.220), vec3(0.196, 0.055, 0.349), vec3(0.420, 0.090, 0.435), vec3(0.690, 0.176, 0.490),
	vec3(0.008, 0.012, 0.063), vec3(0.020, 0.035, 0.145), vec3(0.039, 0.075, 0.255), vec3(0.071, 0.145, 0.376), vec3(0.153, 0.282, 0.533),
	vec3(0.016, 0.008, 0.075), vec3(0.043, 0.027, 0.173), vec3(0.071, 0.071, 0.298), vec3(0.110, 0.180, 0.400), vec3(0.149, 0.400, 0.490),
	vec3(0.063, 0.063, 0.220), vec3(0.196, 0.129, 0.388), vec3(0.490, 0.227, 0.525), vec3(0.914, 0.424, 0.498), vec3(1.000, 0.702, 0.478)
};
const float SUN_DROP[5] = { 0.0, 250.0, 620.0, 620.0, 170.0 };
const float MOON_DROP[5] = { 420.0, 420.0, 0.0, 60.0, 420.0 };

vec3 sky(vec2 p) {
	float h = p.y / HORIZON;
	int now = int(clamp(floor(stage), 0.0, 3.0));
	float later = clamp(stage - float(now), 0.0, 1.0);
	vec3 c[5];
	for (int i = 0; i < 5; i++) {
		c[i] = mix(SKY[now * 5 + i], SKY[now * 5 + 5 + i], later);
	}
	vec3 colour = mix(c[0], c[1], part(0.0, 0.4, h));
	colour = mix(colour, c[2], part(0.4, 0.72, h));
	colour = mix(colour, c[3], part(0.72, 0.92, h));
	colour = mix(colour, c[4], part(0.92, 1.0, h));
	vec3 slat_colour = c[2];

	vec2 s = mod(p, vec2(370.0, 290.0));
	float star = 0.0;
	star += 1.0 - smoothstep(0.4, 1.7, distance(s, vec2(30.0, 40.0)));
	star += 1.0 - smoothstep(0.2, 1.3, distance(s, vec2(110.0, 150.0)));
	star += 1.0 - smoothstep(0.2, 1.3, distance(s, vec2(190.0, 70.0)));
	star += 1.0 - smoothstep(0.4, 1.7, distance(s, vec2(260.0, 210.0)));
	star += 1.0 - smoothstep(0.2, 1.3, distance(s, vec2(330.0, 120.0)));
	star += 1.0 - smoothstep(0.2, 1.3, distance(s, vec2(70.0, 260.0)));
	colour = mix(colour, vec3(1.0), star * (1.0 - part(0.0, 0.75, h)));

	vec2 moon = p - vec2(815.0, 205.0 + mix(MOON_DROP[now], MOON_DROP[now + 1], later));
	float rim = length(moon) - 72.0;
	colour = mix(colour, vec3(0.45, 0.75, 1.0), 0.4 * (1.0 - smoothstep(-40.0, 70.0, rim)));
	vec3 moonlight = mix(vec3(0.95, 0.98, 1.0), vec3(0.42, 0.62, 0.95), part(-72.0, 72.0, moon.y));
	float bars = band(moon.y, 14.0, 17.0, 0.6) + band(moon.y, 30.0, 35.0, 0.6) + band(moon.y, 47.0, 54.0, 0.6);
	colour = mix(colour, mix(moonlight, slat_colour, bars), 1.0 - smoothstep(-0.8, 0.8, rim));

	vec2 centre = vec2(SIZE.x * 0.5, HORIZON + SUN_SIZE * 0.2 - SUN_SIZE * 0.5 + mix(SUN_DROP[now], SUN_DROP[now + 1], later));
	float edge = distance(p, centre) - SUN_SIZE * 0.5;
	colour = mix(colour, rgb(255.0, 80.0, 140.0), 0.55 * (1.0 - smoothstep(-80.0, 80.0, edge)));
	float v = (p.y - centre.y) / SUN_SIZE + 0.5;
	vec3 sun = mix(rgb(255.0, 226.0, 122.0), rgb(255.0, 172.0, 90.0), part(0.05, 0.32, v));
	sun = mix(sun, rgb(255.0, 92.0, 134.0), part(0.32, 0.58, v));
	sun = mix(sun, rgb(224.0, 36.0, 154.0), part(0.58, 0.8, v));
	// Slats get thicker towards the horizon
	float soft = 0.5 / SUN_SIZE;
	float slats = band(v, 0.40, 0.408, soft) + band(v, 0.47, 0.483, soft) + band(v, 0.54, 0.558, soft)
		+ band(v, 0.61, 0.633, soft) + band(v, 0.68, 0.709, soft) + band(v, 0.75, 0.784, soft);
	vec3 gap = mix(colour, slat_colour, 0.75 * (1.0 - smoothstep(-2.0, 2.0, edge)));
	colour = mix(colour, mix(sun, gap, slats), 1.0 - smoothstep(-0.8, 0.8, edge));
	colour += flash * vec3(0.45, 0.4, 0.65) * (1.0 - 0.6 * h);
	float drift = 0.5 + 0.25 * sin(p.x * 0.006 + TIME * 0.12) + 0.25 * sin(p.x * 0.013 - TIME * 0.09 + p.y * 0.02);
	return mix(colour, c[3] * 0.75 + 0.12, fog * smoothstep(0.35, 1.0, h) * (0.45 + 0.45 * drift));
}

// The same outlines as in Main.gd, needed here for their reflection
const vec2 LEFT[9] = { vec2(-5.0, 60.0), vec2(40.0, 22.0), vec2(85.0, 78.0), vec2(130.0, 38.0), vec2(185.0, 104.0), vec2(225.0, 76.0), vec2(285.0, 130.0), vec2(315.0, 116.0), vec2(392.0, 160.0) };
const vec2 RIGHT[9] = { vec2(-5.0, 36.0), vec2(30.0, 58.0), vec2(75.0, 12.0), vec2(135.0, 88.0), vec2(170.0, 62.0), vec2(230.0, 118.0), vec2(262.0, 98.0), vec2(330.0, 146.0), vec2(382.0, 160.0) };

vec3 mirrored_scene(vec2 p) {
	vec3 colour = sky(p);
	float y = 160.0 - (HORIZON - p.y) * 160.0 / 157.0;
	float from_left = (p.x + margin.x) * 400.0 / 506.0;
	float from_right = (SIZE.x + margin.x - p.x) * 400.0 / 506.0;
	float top = 161.0;
	for (int i = 0; i < 8; i++) {
		if (from_left >= LEFT[i].x && from_left < LEFT[i + 1].x) {
			top = min(top, mix(LEFT[i].y, LEFT[i + 1].y, (from_left - LEFT[i].x) / (LEFT[i + 1].x - LEFT[i].x)));
		}
		if (from_right >= RIGHT[i].x && from_right < RIGHT[i + 1].x) {
			top = min(top, mix(RIGHT[i].y, RIGHT[i + 1].y, (from_right - RIGHT[i].x) / (RIGHT[i + 1].x - RIGHT[i].x)));
		}
	}
	colour = mix(colour, rgb(23.0, 6.0, 58.0), smoothstep(-1.0, 1.0, y - top));
	float line = top < 160.0 ? 1.0 - smoothstep(0.8, 2.6, abs(y - top)) : 0.0;
	return mix(colour, rgb(92.0, 242.0, 255.0), line * 0.8);
}

vec3 ground(vec2 p) {
	float below = p.y - HORIZON;
	float h = below / (SIZE.y - HORIZON);
	vec3 colour = mix(rgb(74.0, 15.0, 99.0), rgb(22.0, 5.0, 47.0), part(0.0, 0.45, h));
	colour = mix(colour, rgb(10.0, 3.0, 32.0), part(0.45, 1.0, h));
	float haze = 1.0;
	if (reflections) { // like a wet road: the ripples grow towards you
		float ripple = sin(below * 0.9 - TIME * 2.2) * (1.0 + below * 0.035) + sin(below * 0.31 - TIME * 1.3 + p.x * 0.01) * (1.5 + below * 0.03);
		vec3 mirrored = mirrored_scene(vec2(p.x + ripple, HORIZON - below * 1.25));
		colour = mix(colour, mirrored, 0.62 * (1.0 - 0.75 * min(1.0, h)));
		haze = 0.35;
	}
	// A flat sheet of 24-unit squares, tilted back 80 degrees and seen from 200 units away
	float away = 200.0 * below / (34.73 + 0.985 * below);
	float zoom = 200.0 / (200.0 - 0.985 * away);
	float across = (p.x - SIZE.x * 0.5) / zoom;
	float down_size = 34.73 * 200.0 / pow(34.73 + 0.985 * below, 2.0); // sheet units per pixel
	float across_size = 1.0 / zoom;
	float down_line = abs(mod(away - TIME * 10.0 + 12.0, 24.0) - 12.0);
	float across_line = abs(mod(across + 12.0, 24.0) - 12.0);
	float line = max(
		(1.0 - smoothstep(0.5, 0.5 + down_size, down_line)) * min(1.0, 1.0 / down_size),
		(1.0 - smoothstep(0.5, 0.5 + across_size, across_line)) * min(1.0, 1.0 / across_size)
	);
	colour = mix(colour, rgb(255.0, 63.0, 164.0), 0.85 * line);
	// Haze hides the shimmer where grid lines bunch up at the horizon
	colour = mix(colour, rgb(138.0, 31.0, 124.0), haze * (1.0 - part(0.0, 0.14, h)));
	return mix(colour, rgb(90.0, 18.0, 104.0), haze * 0.6 * (1.0 - part(0.14, 0.4, h)) * part(0.0, 0.14, h));
}

void fragment() {
	vec2 p = UV * size - margin;
	COLOR = vec4(p.y < HORIZON ? sky(p) : ground(p), 1.0);
}
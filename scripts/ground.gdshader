shader_type canvas_item;
// Земля «Фарфоровых глубин». Сетка клеток остаётся грубой (по ней копают и считают столкновения),
// а здесь её края сглаживаются, порода получает каменные грани, руда — кристаллы.

uniform sampler2D cells : filter_nearest;      // материал клетки: 0 воздух … 5 коренная порода
uniform sampler2D surface : filter_linear;     // высота исходной поверхности по столбцам, в клетках
uniform vec3 cols[6];                          // цвета биома, индекс = материал
uniform vec2 grid = vec2(720.0, 260.0);

const vec3 INK = vec3(0.098, 0.106, 0.196);

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i).x, hash2(i + vec2(1.0, 0.0)).x, f.x),
		mix(hash2(i + vec2(0.0, 1.0)).x, hash2(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

// x — расстояние до трещины, y — случайное число грани, zw — место внутри грани
vec4 facets(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	float d1 = 9.0;
	vec2 r1 = vec2(0.0);
	vec2 id = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + hash2(i + o) * 0.8 + 0.1 - f;
			float d = dot(r, r);
			if (d < d1) { d1 = d; r1 = r; id = i + o; }
		}
	}
	float edge = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 r = o + hash2(i + o) * 0.8 + 0.1 - f;
			vec2 df = r - r1;
			if (dot(df, df) > 0.0001) { edge = min(edge, dot(0.5 * (r + r1), normalize(df))); }
		}
	}
	return vec4(edge, hash2(id + 7.3).x, -r1);
}

// грань, освещённая сверху-слева, с тёмной трещиной по краю
vec3 stone(vec3 base, vec4 v, float relief, float crack, float width) {
	float tilt = dot(v.zw, vec2(-0.45, -0.9));
	float lit = 1.0 + relief * ((v.y - 0.5) * 1.1 + tilt * 0.8);
	vec3 c = base * lit;
	c = mix(c, base * 1.22 + 0.03, relief * smoothstep(width * 3.5, width * 1.2, v.x) * step(0.12, tilt));
	return mix(c, base * 0.55, crack * smoothstep(width, width * 0.35, v.x));
}

void fragment() {
	vec2 p = UV * grid;
	// лёгкое дрожание края: иначе видно, что под ним квадраты
	vec2 q = p + (vec2(vnoise(p * 0.55), vnoise(p * 0.55 + 31.0)) - 0.5) * 1.3;
	vec2 b = floor(q - 0.5);
	float solid = 0.0;
	float total = 0.0;
	vec2 pull = vec2(0.0);
	float w[6] = float[](0.0, 0.0, 0.0, 0.0, 0.0, 0.0);
	for (int y = -1; y <= 2; y++) {
		for (int x = -1; x <= 2; x++) {
			vec2 c = b + vec2(float(x), float(y));
			vec2 d = c + 0.5 - q;
			float k = exp(-dot(d, d) * 0.62);
			int m = 0;
			if (c.y >= 0.0) {
				ivec2 at = ivec2(clamp(c, vec2(0.0), grid - 1.0));
				m = int(texelFetch(cells, at, 0).r * 255.0 + 0.5);
			}
			total += k;
			w[m] += k;
			if (m > 0) { solid += k; pull += d * k; }
		}
	}
	solid /= total;
	int mat = 1;
	for (int i = 2; i < 6; i++) {
		if (w[i] > w[mat]) { mat = i; }
	}
	float aa = fwidth(solid) * 0.8 + 0.01;
	float body = smoothstep(0.5 - aa, 0.5 + aa, solid);

	// стена пещеры позади породы
	float deep = p.y - texture(surface, vec2(p.x / grid.x, 0.5)).r;
	vec3 wall = stone(mix(cols[5], cols[2], 0.28), facets(p * 0.075 + 40.0), 0.22, 0.35, 0.035);
	wall *= 1.0 - 0.55 * smoothstep(0.02, 0.5, solid);   // тень у стен
	float cave = smoothstep(1.5, 3.5, deep);

	vec3 c;
	if (mat == 4) {
		// кристаллы: мелкие вытянутые грани с резким светом
		vec4 v = facets(mat2(vec2(0.86, 0.5), vec2(-0.5, 0.86)) * p * vec2(0.36, 0.25));
		float tilt = dot(v.zw, vec2(-0.5, -0.85));
		c = cols[4] * (0.62 + 0.3 * v.y + 0.42 * step(0.02, tilt));
		c = mix(c, vec3(0.9, 1.0, 0.88), 0.75 * step(0.8, v.y) * step(0.1, tilt));
		c = mix(c, cols[4] * 0.34, smoothstep(0.09, 0.03, v.x));
		// тёмная оправа вокруг жилы
		float own = w[4] / max(total * solid, 0.001);
		c = mix(INK * 1.3, c, smoothstep(0.52, 0.68, own));
	} else if (mat == 1) {
		c = stone(cols[1], facets(p * vec2(0.055, 0.09)), 0.10, 0.22, 0.03);
		c *= 0.97 + 0.06 * vnoise(p * 1.6);
	} else if (mat == 3) {
		c = stone(cols[3], facets(p * 0.13), 0.26, 0.75, 0.05);
	} else if (mat == 5) {
		c = stone(cols[5], facets(p * 0.08), 0.2, 0.4, 0.04);
	} else {
		// крупные глыбы разной величины; трещины местами пропадают, иначе видны соты
		vec2 bend = vec2(vnoise(p * 0.045), vnoise(p * 0.045 + 17.0)) * 2.2;
		c = stone(cols[2], facets(p * vec2(0.05, 0.066) + bend), 0.2, 0.42 * smoothstep(0.3, 0.7, vnoise(p * 0.11 + 5.0)), 0.026);
		c *= mix(1.08, 0.82, smoothstep(10.0, 190.0, deep));
	}
	// где порода смотрит вверх — светлая кромка, снизу — тень; по самому краю контур, как у спрайтов
	float up = clamp(pull.y / max(length(pull), 0.001), -1.0, 1.0);
	float rim = smoothstep(0.86, 0.66, solid);
	c = mix(c, c * 1.18 + 0.06, rim * max(up, 0.0));
	c = mix(c, c * 0.68, rim * max(-up, 0.0));
	c = mix(c, INK, 0.85 * smoothstep(0.64, 0.56, solid));

	vec3 back = wall;
	float a = max(body, cave);
	COLOR = vec4(mix(back, c, body), a);
}

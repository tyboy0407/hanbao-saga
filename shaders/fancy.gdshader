shader_type canvas_item;
// 憨包戰紀 — 「動態卡面／動態頭像」：讓 32x32 的像素圖動起來（呼吸、掃光、亮點）。
// 全部對齊像素格子，看起來還是像素圖。

uniform float px = 32.0;          // 像素圖的邊長
uniform vec3 shine : source_color = vec3(1.0, 0.96, 0.72);

void fragment() {
	float t = TIME;
	// 呼吸：大約每秒一次，以底部為基準往下壓一格
	float squash = step(0.5, fract(t * 0.9)) / px;
	vec2 uv = UV;
	uv.y = 1.0 - (1.0 - uv.y) / (1.0 - squash);
	vec4 c = vec4(0.0);
	if (uv.y >= 0.0) {
		c = texture(TEXTURE, uv);
	}
	vec2 g = floor(uv * px);
	// 掃光：一道斜斜的亮帶每隔幾秒掃過去
	float band = fract(t * 0.3) * 3.2 - 1.0;
	float d = abs((g.x + g.y) / (px * 2.0) - band);
	float sweep = smoothstep(0.09, 0.0, d);
	c.rgb = mix(c.rgb, shine, sweep * 0.7 * c.a);
	// 亮點：隨機幾格閃一下
	float n = fract(sin(dot(g, vec2(12.9898, 78.233)) + floor(t * 4.0) * 1.37) * 43758.5453);
	c.rgb = mix(c.rgb, vec3(1.0), step(0.988, n) * 0.85 * c.a);
	COLOR = c;
}

shader_type canvas_item;
// Colours bright text from pale to deep gold. The darker shadow keeps its colour.

uniform float height = 100.0;
varying float y;

void vertex() {
	y = VERTEX.y / height;
}

void fragment() {
	vec3 gold = mix(vec3(1.0, 0.965, 0.824), vec3(0.965, 0.816, 0.42), smoothstep(0.25, 0.52, y));
	gold = mix(gold, vec3(0.788, 0.541, 0.133), smoothstep(0.55, 0.82, y));
	COLOR.rgb = mix(COLOR.rgb, gold, step(0.7, COLOR.r));
}

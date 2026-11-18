shader_type canvas_item;

uniform float flash : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float d = distance(UV, vec2(0.5, 0.5));
	float edge = smoothstep(0.38, 0.72, d);
	COLOR = vec4(1.0, 0.12, 0.1, edge * flash * 0.8);
}

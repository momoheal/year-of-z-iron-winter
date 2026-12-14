shader_type canvas_item;

// Actor-local skin, in ORIGINAL 72x112 cell pixels (sole y=108). Always sample
// inside the selected cell, including mirrored frames and standalone companions.
// No TIME: replay, inspection pause and hit-stop are driven by the actor clock.
uniform vec4 gait = vec4(0.0);       // sin, cos, motion weight, bend
uniform vec4 bearing = vec4(0.0);    // side view, look, lateral travel, effort
uniform float rim = 0.0;
varying vec4 shade;

void vertex() {
	shade = COLOR;
}

void fragment() {
	vec2 cell = vec2(72.0, 112.0);
	vec2 texel = UV / TEXTURE_PIXEL_SIZE;
	vec2 tile = floor(texel / cell) * cell;
	vec2 p = texel - tile;
	float side = bearing.x;
	float low = gait.w;
	float lean = 1.0 - smoothstep(45.0, 87.0, p.y);
	float flex = smoothstep(55.0, 86.0, p.y) * (1.0 - smoothstep(88.0, 105.0, p.y));
	float hip = smoothstep(40.0, 68.0, p.y) * (1.0 - smoothstep(68.0, 91.0, p.y));
	float toe = smoothstep(78.0, 102.0, p.y);
	float body = 1.0 - smoothstep(50.0, 108.0, p.y);
	float weight = gait.z;
	float swing = gait.x * weight;
	float step_up = gait.x * gait.x * weight;
	float arm = smoothstep(7.0, 15.0, abs(p.x - 36.0)) * smoothstep(14.0, 44.0, p.y)
		* (1.0 - smoothstep(45.0 + 20.0 * low, 64.0 + 20.0 * low, p.y));
	float leg = 2.0 * smoothstep(30.0, 42.0, p.x) - 1.0;
	float rise = max(0.0, leg * gait.x);
	float force = bearing.w;
	float lift = rise * rise * (2.2 + low * 1.2 + force * 1.4) * weight;
	// Bend above the knees; preserve the face, backpack and boot height.
	// Side silhouettes tuck the hips back, put the knees ahead and angle the torso.
	p.y -= low * (24.5 * (1.0 - smoothstep(42.0, 102.0, p.y)) + hip * 0.8);
	p.x -= low * side * (lean * 6.0 - hip * 3.0 + flex * 7.0);
	p.x += low * (p.x - 36.0) * 0.19 * smoothstep(64.0, 100.0, p.y);
	p.x -= bearing.y * (1.0 - smoothstep(12.0, 52.0, p.y)) * 2.5;
	// Weight transfer, counter-rotation and boot lift instead of moving the card.
	p.y += lift * toe + (1.3 + force * 0.8) * step_up * body;
	p.x += leg * toe * gait.y * weight * (1.8 + 2.5 * low);
	p.x += flex * leg * swing * (1.4 + 1.3 * low);
	p.x += swing * (1.05 * hip - 0.8 * lean + (1.75 + force) * arm);
	p.x -= bearing.z * weight * (lean * (1.8 + force * 2.6) + hip * 0.75);
	p.y += swing * arm * leg * (1.2 + force);
	vec2 st = (tile + clamp(p, vec2(0.5), cell - vec2(0.5))) * TEXTURE_PIXEL_SIZE;
	vec4 paint = texture(TEXTURE, st);
	// A narrow cold highlight on the cloth's light-facing edge. No outer outline,
	// no change to environment occlusion or actor alpha.
	float edge = max(0.0, paint.a - texture(TEXTURE, (tile + clamp(p - vec2(1.2, 1.6), vec2(0.5), cell - vec2(0.5))) * TEXTURE_PIXEL_SIZE).a);
	paint.rgb += vec3(0.15, 0.185, 0.22) * (edge * rim + 0.075 * rim * lean);
	COLOR = paint * shade;
}

// "Sharper surfaces": the game's pictures are small, and spread over a wall the
// plain way each of their dots melts into the next. Read this way an enlarged
// dot keeps a firm middle and a short slope to its neighbours. A picture that
// is not enlarged is read as always.
global uniform float crisp; // 1 with the setting on, else 0

vec4 read_crisp(sampler2D picture, vec2 spot) {
	vec2 size = vec2(textureSize(picture, 0));
	vec2 dots = spot * size - 0.5;
	vec2 wide = fwidth(dots); // dots of the picture to one dot of the screen
	float large = clamp(1.0 - max(wide.x, wide.y), 0.0, 1.0) * crisp;
	vec2 whole = floor(dots);
	vec2 part = clamp((dots - whole - 0.5) * (1.0 + large) + 0.5, 0.0, 1.0);
	return textureGrad(picture, (whole + 0.5 + part) / size, dFdx(spot), dFdy(spot));
}

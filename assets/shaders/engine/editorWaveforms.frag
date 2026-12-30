// i think i wanna rewrite waveforms so bad

#pragma header

const vec3 gradient1 = vec3(114.0/255.0, 81.0/255.0, 135.0/255.0);
const vec3 gradient2 = vec3(144.0/255.0, 80.0/255.0, 186.0/255.0);

const vec4 outlineColor = vec4(0.1);
const vec3 lowDetailCol = vec3(0.0, 0.0, 1.0);

uniform vec2 textureRes;
uniform float pixelOffset;

uniform float playerPosition;

uniform sampler2D waveformTexture;
uniform vec2 waveformSize;

uniform bool lowDetail;

uniform float volume;

float getAmplitude(float x) {
	#if (defined(GL_ES) || __VERSION__ < 130)
	float pixelID = floor(x / 3.0);
	vec4 pixel = texture2D(waveformTexture, vec2(mod(pixelID, waveformSize.x) + 0.5, floor(pixelID / waveformSize.x) + 0.5) / waveformSize);

	float channel = x - pixelID * 3.0;
	if (channel < 1.0) return pixel.r * volume;
	else if (channel < 2.0) return pixel.g * volume;
	else return pixel.b * volume;
	#else
	if (x < 0.0) return 0.0;

	uint width = uint(waveformSize.x);

	uint i = uint(x);
	uint pixelID = uint(x / 3.0);
	ivec2 coord = ivec2(int((pixelID % width)), int(pixelID / width));
	if (coord.x >= int(waveformSize.x) || coord.y >= int(waveformSize.y)) return 0.0;

	int channel = int(x) - int(pixelID) * 3;
	vec4 pixel = texelFetch(waveformTexture, coord, 0);
	return (channel == 0 ? pixel.r : (channel == 1 ? pixel.g : pixel.b)) * volume;
	#endif
}

float getAmpWidth(float amplitude) {
	return (1.0-amplitude) * textureRes.x;
}

bool inWaveForm(vec2 pixel, float width) {
	float widthdiv2 = width/2.0;
	return pixel.x > widthdiv2 && pixel.x < textureRes.x-widthdiv2;
}

float getHighlight(float ampWidth) {
	float remapCoord = (ampWidth/textureRes.x)/2.0;
	float mappedCoord = map(openfl_TextureCoordv.x, remapCoord, 1.0-remapCoord, 0.0, 1.0);
	return 1.0-(abs(mappedCoord-0.5)*2.0);
}

vec4 outlineWaveform(vec2 pixel, vec2 offset) {
	float amplitude = getAmplitude(pixel.y - offset.y);
	float ampWidth = (1.0-amplitude) * textureRes.x;

	if (inWaveForm(pixel, ampWidth)) return vec4(0.0);
	else return outlineColor*mix(0.5, 0.8, amplitude);
}

vec4 highDetailWaveform(vec2 pixel, float amplitude, float ampWidth) {
	vec3 gradientColor = mix(gradient1, gradient2, openfl_TextureCoordv.x);
	gradientColor *= pixel.y+pixelOffset>playerPosition ? 0.7 : 1.0;
	gradientColor = mix(gradientColor, gradientColor * vec3(1.8), map(getHighlight(amplitude), 0.0, 1.0, 0.5, 1.0));

	float ampWidthHighlight = getAmpWidth(amplitude/3.0);
	if (inWaveForm(pixel, ampWidthHighlight))
		gradientColor = mix(gradientColor, gradientColor * vec3(1.8), map(getHighlight(ampWidthHighlight), 0.0, 1.0, 0.5, 1.0));

	return vec4(vec3(gradientColor * mix(0.5, 0.8, amplitude))*openfl_Alphav, openfl_Alphav)
		- outlineWaveform(pixel, vec2(0.0, -1.0))
		- outlineWaveform(pixel, vec2(0.0, 1.0));
}

vec4 lowDetailWaveform(vec2 pixel, float amplitude, float ampWidth) {
	return vec4(lowDetailCol * (pixel.y+pixelOffset>playerPosition ? 0.7 : 1.0), 1.0);
}

void main()
{
	vec2 pixel = openfl_TextureCoordv * textureRes;
	pixel.y += pixelOffset;

	float amplitude = getAmplitude(pixel.y);
	float ampWidth = getAmpWidth(amplitude);

	vec4 col;
	if (!inWaveForm(pixel, ampWidth)) col = vec4(0.0);
	else if (lowDetail) col = lowDetailWaveform(pixel, amplitude, ampWidth);
	else col = highDetailWaveform(pixel, amplitude, ampWidth);

	gl_FragColor = col;
}
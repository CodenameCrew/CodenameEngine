package funkin.backend.shaders;

import openfl.Assets;

@:deprecated("Use funkin.backend.shaders.FunkinShader.fromFile instead.")
class CustomShader extends FunkinShader {
	public function new(name:String, ?glslVersion:String) {
		super();
		loadShaderFile(Paths.fragShader(name), Paths.vertShader(name), glslVersion);
	}
}
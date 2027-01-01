package funkin.editors.ui;

import flixel.util.FlxColor;
import funkin.backend.FunkinText;

class UIText extends FunkinText {
	@:deprecated("UIText.optimized is soon to be removed")
	public var optimized:Bool = false;
	// PUTTING THIS HERE IN CASE IMMA MAKE FUTURE CHANGES
	public function new(x, y, w, text, size:Int = 15, color:FlxColor = 0xFFFFFFFF, ?outline:Bool = true) {
		super(x, y, w, text, size, false);
		this.color = color;

		if (outline) {
			this.borderStyle = OUTLINE_FAST;
			this.borderColor = 0x88000000;
			this.borderSize = 1;
		}
		this.active = false;
		this.antialiasing = false;
		this.pixelPerfectRender = true;

		// this.textField.antiAliasType = ADVANCED;
		// this.textField.sharpness = 400;
	}
}
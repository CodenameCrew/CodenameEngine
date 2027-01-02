package funkin.editors.ui;

class UINumericStepper extends UITextBox {
	public var value(default, set):Float;
	public var precision:Int = 0;
	public var min:Null<Float> = null;
	public var max:Null<Float> = null;
    public var multi:Float = 5;
    public var useButtons:Bool = false;
	public var step:Float = 1;

    public var minButton:Null<UIButton> = null;
    public var maxButton:Null<UIButton> = null;

	public function new(x:Float, y:Float, value:Float = 0, step:Float = 1, precision:Int = 0, ?min:Float, ?max:Float, w:Int = 180, h:Int = 32, small:Bool = false, useButtons:Bool = false, multi:Float = 5) {
		super(x, y, "", w - h, h, false, small);

		onChange = __onChange;

		this.precision = precision;
		this.min = min;
		this.max = max;
		this.step = step;
        this.multi = multi;
		this.useButtons = useButtons;

        if(w - h < 64) useButtons = false;

        if(useButtons){
            members.push(maxButton = new UIButton(x + bWidth - 32, y, '+', () -> {
                value += (FlxG.keys.pressed.SHIFT) ? multi * step : step; updateButton();
            }, 32, h * 0.5));
            maxButton.color = FlxColor.LIME;

            members.push(minButton = new UIButton(x + bWidth - 32, y + (h * 0.5), '-', () -> {
                value -= (FlxG.keys.pressed.SHIFT) ? multi * step : step; updateButton();
            }, 32, h * 0.5));
            minButton.color = FlxColor.RED;
        }

		set_value(value);
	}

	private function __onChange(text:String) {
		var f = Std.parseFloat(text);
		if (Math.isNaN(f)) return;
		value = f;
	}

	private function set_value(v:Float) {
		if (min != null && max != null) {
			v = CoolUtil.bound(v, min, max);
		} else if (min != null) {
			v = Math.max(v, min);
		} else if (max != null) {
			v = Math.min(v, max);
		}
		// charter leak fix
		final targetText = Std.string(FlxMath.roundDecimal(v, precision));
		if (label.text != targetText) label.text = targetText;
		return value = v;
	}

    function updateButton(){
        minButton.color = (value == min) ? FlxColor.GRAY : FlxColor.RED;
        maxButton.color = (value == max) ? FlxColor.GRAY : FlxColor.LIME;
    }
}

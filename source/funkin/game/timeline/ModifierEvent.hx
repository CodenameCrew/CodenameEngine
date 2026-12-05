package funkin.game.timeline;

import funkin.game.modchart.ModchartManager;

@:access(funkin.game.modchart.ModchartManager)
class ModifierEvent extends TimelineEvent {
	public var modchart:ModchartManager;
	public var name:String;
	public var field:Int;

	public var modifierStart:Float;
	public var modifierRange:Float;
	public var modifierAdd:Bool = false;

	override function start() {
		onStart(this);

		if (modifierAdd || Math.isNaN(modifierStart))
			modifierStart = modchart.get(name, field);
		if (!modifierAdd)
			modifierRange = modifierRange - modifierStart;
	}

	override function tick(percent:Float, beat:Float) {
		modchart.setUnsafe(name, modifierStart + modifierRange * percent, field);
	}

	public function new(time:Float, duration:Float, ease:EaseFunction, modchart:ModchartManager, name:String, field:Int, end:Float, ?start:Float, ?additive:Bool) {
		super(time, duration, ease);
		this.modchart = modchart;
		this.name = name;
		this.field = field;

		modifierRange = end;
		modifierStart = start != null ? start : Math.NaN;
		modifierAdd = additive == true;
	}
}
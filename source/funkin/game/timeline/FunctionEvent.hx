package funkin.game.timeline;

import haxe.Constraints.Function;

class FunctionEvent extends TimelineEvent {
	public var valueStart:Float = 0;
	public var valueRange:Float = 0;
	public var valueFunc:(value:Float, beat:Float)->Void;
	public var blankFunc:Void->Void;

	override function tick(percent:Float, beat:Float) {
		if (valueFunc != null)
			valueFunc(valueStart + valueRange * percent, beat);
		else
			blankFunc();
	}

	public function new(time:Float, duration:Float, ease:EaseFunction, start:Float, end:Float, func:Function, ?isBlank:Bool = false) {
		super(time, duration, ease);
		valueStart = start;
		valueRange = end - start;
		valueFunc = isBlank ? null : cast func;
		blankFunc = isBlank ? cast func : null;
	}
}
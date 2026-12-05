package funkin.game.timeline;

import funkin.game.modchart.ModchartManager;
import funkin.backend.system.Conductor;

enum abstract TimeStyle(Int) from Int to Int {
	var AT_BEAT;
	var AT_STEP;
	var AT_MILISECOND;
}

class ConductorTimeline extends FlxBasic {
	public var events:Array<TimelineEvent> = [];
	public var running:Array<TimelineEvent> = [];
	public var next:Int = 0;

	public function runFunction(timeStyle:TimeStyle, time:Float, func:Void->Void) {
		var ev = new FunctionEvent(interpTime(time, timeStyle), 0, FlxEase.linear, 0, 1, func, true);
		add(ev);
		return ev;
	}
	public function easeFunction(timeStyle:TimeStyle, time:Float, duration:Float, ease:EaseFunction, start:Float, end:Float, func:(value:Float, beat:Float)->Void) {
		var startTime = interpTime(time, timeStyle);
		var endTime = interpTime(time + duration, timeStyle);
		var ev = new FunctionEvent(startTime, endTime - startTime, ease, start, end, func);
		add(ev);
		return ev;
	}

	public function setModifier(timeStyle:TimeStyle, time:Float, name:String, value:Float, ?field:Int = -1) {
		var mods = requestModchart();
		if (mods == null)
			return null;

		name = mods.adjustName(name);
		if (name == null)
			return null;

		var startTime = interpTime(time, timeStyle);
		if (field < 0) {
			for (i in 1...mods.storage.length) {
				var ev = new ModifierEvent(startTime, 0, FlxEase.linear, mods, name, i, value);
				add(ev);
			}
			field = 0;
		}
		var ev = new ModifierEvent(startTime, 0, FlxEase.linear, mods, name, field, value);
		add(ev);
		return ev;
	}
	public function easeModifier(timeStyle:TimeStyle, time:Float, duration:Float, ease:EaseFunction, name:String, value:Float, ?field:Int = -1, ?start:Float) {
		var mods = requestModchart();
		if (mods == null)
			return null;

		name = mods.adjustName(name);
		if (name == null)
			return null;

		var startTime = interpTime(time, timeStyle);
		var endTime = interpTime(time + duration, timeStyle);
		if (field < 0) {
			for (i in 1...mods.storage.length) {
				var ev = new ModifierEvent(startTime, endTime - startTime, ease, mods, name, i, value, start);
				add(ev);
			}
			field = 0;
		}
		var ev = new ModifierEvent(startTime, endTime - startTime, ease, mods, name, field, value, start);
		add(ev);
		return ev;
	}

	public dynamic function requestModchart():ModchartManager {return null;}

    public function add(event:TimelineEvent) {
        // immidately sort it
        var i = events.length;
        while (i > 0 && events[i - 1].time > event.time)
            --i;
        events.insert(i, event);
    }

	override function update(elapsed:Float) {
		while (next < events.length && events[next].time <= Conductor.songPosition) {
            running.push(events[next]);
            ++next;
        }

		var i = 0;
        while (i < running.length) {
			if (running[i].run(Conductor.songPosition, Conductor.curBeatFloat)) {
				running[i].onComplete(running[i]);
				running.splice(i, 1);
			} else
				++i;
        }
	}
	
	public static function interpTime(time:Float, style:TimeStyle) {
		return switch style {
			case AT_MILISECOND:
				time;
			case AT_STEP:
				Conductor.getStepsInTime(time);
			default:
				Conductor.getBeatsInTime(time);
		};
	}
}
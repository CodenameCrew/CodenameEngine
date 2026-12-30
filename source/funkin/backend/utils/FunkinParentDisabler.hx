package funkin.backend.utils;

import flixel.sound.FlxSound;
import flixel.tweens.FlxTween;
import flixel.util.FlxTimer;

/**
 * FlxBasic allowing you to disable those elements from the parent state while this substate is opened
 * - Tweens
 * - Camera Movement
 * - Timers
 * - Sounds
 *
 * To use, add `add(new FunkinParentDisabler());` after `super.create();` in your `create` function.
 */
class FunkinParentDisabler extends FlxBasic {
	var __tweens:Array<FlxTween>;
	var __cameras:Array<FlxCamera>;
	var __timers:Array<FlxTimer>;
	var __sounds:Array<FlxSound>;
    var __excludeList:Array<ParentDisableable>;
	var __replaceUponDestroy:Bool;
	var __restoreUponDestroy:Bool;

	public function new(replaceUponDestroy:Bool = false, restoreUponDestroy:Bool = true, ?excludeList:Array<ParentDisableable>) {
		super();
		__replaceUponDestroy = replaceUponDestroy;
		__restoreUponDestroy = restoreUponDestroy;
		__excludeList = excludeList;

		@:privateAccess {
			// tweens
			__tweens = FlxTween.globalManager._tweens.copy();
			if (__excludeList != null && __excludeList.length != 0) {
				__tweens.filter(t -> !__excludeList.contains(t));
				FlxTween.globalManager._tweens = [for (t in __excludeList) if (t is FlxTween) cast t];
			}
			else FlxTween.globalManager._tweens.resize(0);

			// timers
			__timers = FlxTimer.globalManager._timers.copy();
			if (__excludeList != null && __excludeList.length != 0) {
				__timers.filter(t -> !__excludeList.contains(t));
				FlxTimer.globalManager._timers = [for (t in __excludeList) if (t is FlxTimer) cast t];
			}
			else FlxTimer.globalManager._timers.resize(0);

			// cameras
			__cameras = [for (c in FlxG.cameras.list) if (!c.paused && (__excludeList == null || __excludeList.length == 0 || !__excludeList.contains(c))) c];
			for (c in __cameras) c.paused = true;

			// sounds
			__sounds = [for (s in FlxG.sound.list) if (s.playing && !s.persist && (__excludeList == null || __excludeList.length == 0 || !__excludeList.contains(s))) s];
			for (s in __sounds) s.pause();
		}
	}

	public override function draw() {}

	public function reset() {
		__tweens.resize(0);
		__cameras.resize(0);
		__timers.resize(0);
		__sounds.resize(0);
		__excludeList?.resize(0);
	}

	public override function destroy() {
		super.destroy();
		@:privateAccess {
			if (!__restoreUponDestroy) {
				for (t in __tweens) { t.cancel(); t.destroy(); };
				for (t in __timers) { t.cancel(); t.destroy(); };
				return;
			}
			if (__replaceUponDestroy) {
				FlxTween.globalManager._tweens = __tweens;
				FlxTimer.globalManager._timers = __timers;
			} else {
				for (t in __tweens) FlxTween.globalManager._tweens.push(t);
				for (t in __timers) FlxTimer.globalManager._timers.push(t);
			}
			for (c in __cameras) c.paused = false;
			for (s in __sounds) s.play();
		}
	}
}

abstract ParentDisableable(Any) {
	@:from static inline function tween(t:FlxTween):ParentDisableable return cast t;
	@:from static inline function timer(t:FlxTimer):ParentDisableable return cast t;
	@:from static inline function camera(c:FlxCamera):ParentDisableable return cast c;
	@:from static inline function sound(s:FlxSound):ParentDisableable return cast s;
}

package funkin.backend;

import flixel.FlxBasic;
import flixel.FlxState;
import flixel.FlxSubState;
import funkin.backend.scripting.DummyScript;
import funkin.backend.scripting.Script;
import funkin.backend.scripting.ScriptPack;
import funkin.backend.scripting.events.*;
import funkin.backend.system.Conductor;
import funkin.backend.system.Controls;
import funkin.backend.system.interfaces.IBeatReceiver;
import funkin.backend.system.interfaces.IBeatCancellableReceiver;
import funkin.options.PlayerSettings;
#if TOUCH_CONTROLS
import mobile.funkin.backend.system.input.MobileInputID;
import mobile.objects.Hitbox;
import mobile.objects.TouchPad;
#end

/**
 * Base class for all the sub states.
 * Handles the scripts, the transitions, and the beat and step events.
**/
class MusicBeatSubstate extends FlxSubState implements IBeatCancellableReceiver
{
	private var lastBeat:Float = 0;
	private var lastStep:Float = 0;

	/**
	 * Whenever the Conductor auto update should be enabled or not.
	 */
	public var cancelConductorUpdate:Bool = false;

	/**
	 * Whether this specific substate can open custom transitions
	 */
	public var canOpenCustomTransition:Bool = false;
	/**
	 * Current step
	 */
	public var curStep(get, never):Int;
	/**
	 * Current beat
	 */
	public var curBeat(get, never):Int;
	/**
	 * Current beat
	 */
	public var curMeasure(get, never):Int;
	/**
	 * Current step, as a `Float` (ex: 4.94, instead of 4)
	 */
	public var curStepFloat(get, never):Float;
	/**
	 * Current beat, as a `Float` (ex: 1.24, instead of 1)
	 */
	public var curBeatFloat(get, never):Float;
	/**
	 * Current beat, as a `Float` (ex: 1.24, instead of 1)
	 */
	public var curMeasureFloat(get, never):Float;
	/**
	 * Current song position (in milliseconds).
	 */
	public var songPos(get, never):Float;

	inline function get_curStep():Int
		return Conductor.curStep;
	inline function get_curBeat():Int
		return Conductor.curBeat;
	inline function get_curMeasure():Int
		return Conductor.curMeasure;
	inline function get_curStepFloat():Float
		return Conductor.curStepFloat;
	inline function get_curBeatFloat():Float
		return Conductor.curBeatFloat;
	inline function get_curMeasureFloat():Float
		return Conductor.curMeasureFloat;
	inline function get_songPos():Float
		return Conductor.songPosition;

	/**
	 * Current injected script attached to the state. To add one, create a file at path "data/states/stateName" (ex: "data/states/PauseMenuSubstate.hx")
	 */
	public var stateScripts:ScriptPack;

	public var scriptsAllowed:Bool = true;

	public var scriptName:String = null;

	/**
	 * Game Controls. (All players / Solo)
	 */
	public var controls(get, never):Controls;

	/**
	 * Game Controls (Player 1 only)
	 */
	public var controlsP1(get, never):Controls;

	/**
	 * Game Controls (Player 2 only)
	 */
	public var controlsP2(get, never):Controls;

	inline function get_controls():Controls
		return PlayerSettings.solo.controls;
	inline function get_controlsP1():Controls
		return PlayerSettings.player1.controls;
	inline function get_controlsP2():Controls
		return PlayerSettings.player2.controls;

	#if TOUCH_CONTROLS
	public var touchPad:TouchPad;
	public var hitbox:Hitbox;
	public var hboxCam:FlxCamera;
	public var tpadCam:FlxCamera;

	public function addTouchPad(dpad:String, action:String):Void
	{
		removeTouchPad();
		touchPad = new TouchPad(dpad, action);
		add(touchPad);
	}

	public function removeTouchPad():Void
	{
		if (touchPad != null)
		{
			remove(touchPad);
			touchPad = FlxDestroyUtil.destroy(touchPad);
		}

		if (tpadCam != null)
		{
			FlxG.cameras.remove(tpadCam);
			tpadCam = FlxDestroyUtil.destroy(tpadCam);
		}
	}

	public function addHitbox(?defaultDrawTarget:Bool = false):Void
	{
		removeHitbox();
		hitbox = new Hitbox(Options.extraHints);
		hboxCam = new FlxCamera();
		hboxCam.bgColor.alpha = 0;
		FlxG.cameras.add(hboxCam, defaultDrawTarget);
		hitbox.cameras = [hboxCam];
		hitbox.visible = false;
		add(hitbox);
	}

	public function removeHitbox():Void
	{
		if (hitbox != null)
		{
			remove(hitbox);
			hitbox = FlxDestroyUtil.destroy(hitbox);
		}

		if (hboxCam != null)
		{
			FlxG.cameras.remove(hboxCam);
			hboxCam = FlxDestroyUtil.destroy(hboxCam);
		}
	}

	public function addTouchPadCamera(?defaultDrawTarget:Bool = false):Void
	{
		if (touchPad != null && tpadCam == null)
		{
			tpadCam = new FlxCamera();
			tpadCam.bgColor.alpha = 0;
			FlxG.cameras.add(tpadCam, defaultDrawTarget);
			touchPad.cameras = [tpadCam];
		}
	}
	#end


	public function new(scriptsAllowed:Bool = true, ?scriptName:String) {
		super();
		this.scriptsAllowed = #if SOFTCODED_STATES scriptsAllowed #else false #end;
		this.scriptName = scriptName;
	}

	function loadScript() {
		var className = Type.getClassName(Type.getClass(this));
		if (stateScripts == null)
			(stateScripts = new ScriptPack(className)).setParent(this);
		if (scriptsAllowed) {
			if (stateScripts.scripts.length == 0) {
				var scriptName = this.scriptName != null ? this.scriptName : className.substr(className.lastIndexOf(".")+1);
				for (i in funkin.backend.assets.ModsFolder.getLoadedMods()) {
					var path = Paths.script('data/states/${scriptName}/LIB_$i');
					var script = Script.create(path);
					if (script is DummyScript) continue;
					script.remappedNames.set(script.fileName, '$i:${script.fileName}');
					stateScripts.add(script);
					script.load();
				}
			}
			#if EXPERMENTAL_SCRIPT_RELOADING
			else stateScripts.reload();
			#end
		}
	}

	public override function tryUpdate(elapsed:Float):Void
	{
		if (persistentUpdate || subState == null) {
			callOne("preUpdate", elapsed);
			update(elapsed);
			callOne("postUpdate", elapsed);
		}

		// if (subState == null && (MusicBeatState.ALLOW_DEV_RELOAD && controls.DEV_RELOAD)) {
		// 	Logs.trace("Reloading Current SubState...", INFO, YELLOW);
		// 	var test = Type.createInstance(Type.getClass(this), [this.scriptsAllowed, this.scriptName]);
		// 	parent.openSubState(test);
		// }

		if (_requestSubStateReset) {
			_requestSubStateReset = false;
			resetSubState();
		}

		if (subState != null)
			subState.tryUpdate(elapsed);
	}

	override function close() {
		var event = event("onClose", new CancellableEvent());
		if (!event.cancelled) {
			super.close();
			call("onClosePost");
		}
	}

	override function create()
	{
		loadScript();
		super.create();
		#if TOUCH_CONTROLS
		var parentHasMenuTouchControls = false;
		if (parent is MusicBeatState)
		{
			final parentState:MusicBeatState = cast parent;
			parentHasMenuTouchControls = hasMenuTouchControls(parentState.touchPad);
		}
		else if (parent is MusicBeatSubstate)
		{
			final parentState:MusicBeatSubstate = cast parent;
			parentHasMenuTouchControls = hasMenuTouchControls(parentState.touchPad);
		}

		if (touchPad == null && !parentHasMenuTouchControls)
			addTouchPad("LEFT_FULL", "A_B");
		addTouchPadCamera();
		#end
		call("create");
	}

	#if TOUCH_CONTROLS
	private static function hasMenuTouchControls(touchPad:TouchPad):Bool
		return touchPad != null
			&& touchPad.trackedButtons.exists(MobileInputID.UP)
			&& touchPad.trackedButtons.exists(MobileInputID.A)
			&& touchPad.trackedButtons.exists(MobileInputID.B);
	#end

	public override function createPost() {
		super.createPost();
		call("postCreate");
	}
	public function call(name:String, ?args:Array<Dynamic>, ?defaultVal:Dynamic):Dynamic {
		// calls the function on the assigned script
		if(stateScripts != null)
			return stateScripts.call(name, args);
		return defaultVal;
	}

	public function callOne(name:String, arg:Dynamic, ?defaultVal:Dynamic):Dynamic {
		// calls the function on the assigned script with a single argument
		if(stateScripts != null)
			return stateScripts.callOne(name, arg);
		return defaultVal;
	}

	public function event<T:CancellableEvent>(name:String, event:T):T {
		if(stateScripts != null)
			stateScripts.event(name, event);
		return event;
	}

	override function update(elapsed:Float)
	{
		callOne("update", elapsed);
		super.update(elapsed);
	}

	@:noCompletion private var __beatReceivers:Array<IBeatReceiver> = [];
	@:noCompletion private var __beatReceiversDirty:Bool = true;
	@:noCompletion private var __lastMemberLength:Int = -1;

	function __refreshBeatReceivers():Void {
		__beatReceiversDirty = false;
		__lastMemberLength = members.length;
		__beatReceivers.resize(0);
		for (e in members)
			if (e != null && e is IBeatReceiver)
				__beatReceivers.push(cast e);
	}

	override function onMemberAdd(member:FlxBasic):Void {
		super.onMemberAdd(member);
		__beatReceiversDirty = true;
	}

	override function onMemberRemove(member:FlxBasic):Void {
		super.onMemberRemove(member);
		__beatReceiversDirty = true;
	}

	@:dox(hide) public function stepHit(curStep:Int):Void
	{
		if (__beatReceiversDirty || members.length != __lastMemberLength) __refreshBeatReceivers();
		for(e in __beatReceivers) e.stepHit(curStep);
		callOne("stepHit", curStep);
	}

	@:dox(hide) public function beatHit(curBeat:Int):Void
	{
		if (__beatReceiversDirty || members.length != __lastMemberLength) __refreshBeatReceivers();
		for(e in __beatReceivers) e.beatHit(curBeat);
		callOne("beatHit", curBeat);
	}

	@:dox(hide) public function measureHit(curMeasure:Int):Void
	{
		if (__beatReceiversDirty || members.length != __lastMemberLength) __refreshBeatReceivers();
		for(e in __beatReceivers) e.measureHit(curMeasure);
		callOne("measureHit", curMeasure);
	}

	/**
	 * Shortcut to `FlxMath.lerp` or `CoolUtil.lerp`, depending on `fpsSensitive`
	 * @param v1 Value 1
	 * @param v2 Value 2
	 * @param ratio Ratio
	 * @param fpsSensitive Whenever the ratio should not be adjusted to run at the same speed independent of framerate.
	 */
	public function lerp(v1:Float, v2:Float, ratio:Float, fpsSensitive:Bool = false) {
		if (fpsSensitive)
			return FlxMath.lerp(v1, v2, ratio);
		else
			return CoolUtil.fpsLerp(v1, v2, ratio);
	}

	/**
	 * SCRIPTING STUFF
	 */
	public override function openSubState(subState:FlxSubState) {
		var e = event("onOpenSubState", EventManager.get(StateEvent).recycle(subState));
		if (!e.cancelled)
			super.openSubState(e.substate is FlxSubState ? cast e.substate : subState);
	}

	public override function closeSubState() {
		var e = event("onCloseSubState", EventManager.get(StateEvent).recycle(subState));
		if (!e.cancelled)
			super.closeSubState();
	}

	public override function onResize(w:Int, h:Int) {
		super.onResize(w, h);
		event("onResize", EventManager.get(ResizeEvent).recycle(w, h, null, null));
	}

	public override function destroy() {
		#if TOUCH_CONTROLS
		removeTouchPad();
		removeHitbox();
		#end
		super.destroy();
		call("destroy");
		stateScripts = FlxDestroyUtil.destroy(stateScripts);
	}

	public override function switchTo(nextState:FlxState) {
		var e = event("onStateSwitch", EventManager.get(StateEvent).recycle(nextState));
		if (e.cancelled)
			return false;
		return super.switchTo(e.substate);
	}

	public override function onFocus() {
		super.onFocus();
		call("onFocus");
	}

	public override function onFocusLost() {
		super.onFocusLost();
		call("onFocusLost");
	}

	public var parent:FlxState;

	public function onSubstateOpen() {}

	public override function resetSubState() {
		super.resetSubState();
		if (subState != null && subState is MusicBeatSubstate) {
			var subState:MusicBeatSubstate = cast subState;
			subState.parent = this;
			subState.onSubstateOpen();
		}
	}
}

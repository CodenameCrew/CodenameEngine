package funkin.backend.system.modules;

import flixel.FlxState;
import funkin.backend.assets.ModsFolder;
import funkin.backend.scripting.Script;
import funkin.backend.scripting.ScriptPack;
import funkin.menus.MainMenuState;
import haxe.CallStack;
import haxe.CallStack.StackItem;
import haxe.Timer;
import haxe.io.Path;
import openfl.Lib;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.BlendMode;
import openfl.display.Shape;
import openfl.display.Sprite;
import openfl.display.Stage;
import openfl.errors.Error;
import openfl.events.ErrorEvent;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.events.MouseEvent;
import openfl.events.UncaughtErrorEvent;
import flixel.text.FlxText;
import flixel.text.FlxText.FlxTextAlign;
import flixel.text.FlxText.FlxTextBorderStyle;
import openfl.geom.ColorTransform;
import openfl.ui.Keyboard;
import openfl.geom.Rectangle;
import openfl.desktop.Clipboard;

/**
 * Keeps the game window open when something throws, and draws an in-game screen instead of the native crash dialog.
 * `Main.new` calls `init()` before the Flixel loop starts.
 */
final class CrashHandler {
	/** While true, `FunkinGame` does not update the state that just crashed. */
	public static var blocking:Bool = false;

	static var overlay:CrashOverlay;
	static var recovered:Bool = false;
	static var installed:Bool = false;

	public static function init() {
		if (installed || Lib.current == null || Lib.current.loaderInfo == null) return;
		installed = true;
		// Do not removeEventListener first. OpenFL's map is still null until a listener is added, and that removal throws.
		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onUncaughtError);
		#if cpp
		untyped __global__.__hxcpp_set_critical_error_handler(onError);
		#elseif hl
		hl.Api.setErrorHandler(onError);
		#end
		//trace("CrashHandler Init!! yeeeessss");
	}

	public static function onUncaughtError(e:UncaughtErrorEvent) {
		e.preventDefault();
		e.stopPropagation();
		e.stopImmediatePropagation();
		FlxG.mouse.visible = true;
		if (blocking) return;
		present(describe(e.error), CallStack.exceptionStack());
	}

	#if (cpp || hl)
	static function onError(message:Dynamic):Void {
		// hxcpp shows a native dialog and calls exit(1) if this handler returns.
		// A normal throw skips that and comes back through onUncaughtError.
		if (!blocking)
			present(Std.string(message), CallStack.exceptionStack());
		throw Std.string(message);
	}
	#end

	// Close the game.
	public static function quitGame():Void {
		try openfl.system.System.exit(0) catch (_:Dynamic) {}
	}

	// Reset the mod
	public static function resetMod():Void {
		if (recovered) return;
		recovered = true;

		try {
			if (FlxG.keys != null) FlxG.keys.reset();
		} catch (_:Dynamic) {}

		try {
			MusicBeatState.skipTransIn = MusicBeatState.skipTransOut = true;
			ModsFolder.switchMod(ModsFolder.currentModFolder != null ? ModsFolder.currentModFolder : null);
		} catch (err:Dynamic) {
			trace('Could not reset mod: $err');
			recovered = false;
			return;
		}

		blocking = false;
		if (overlay != null) overlay.dismiss();
	}

	public static function clearOverlay(screen:CrashOverlay) {
		if (overlay == screen) overlay = null;
	}

	public static function present(message:String, stack:Array<StackItem>) {
		if (blocking) return;
		blocking = true;
		recovered = false;

		var report = formatReport(message, stack);
		trace(report);
		quarantine();

		try {
			showOverlay(report);
		} catch (err:Dynamic) {
			trace('Crash overlay failed: $err');
			blocking = false;
			// this is kinda contradicting.. atleast for me
			// quitGame for safety measures atp im not returning back to the menu zlawg. - hero
			quitGame();
		}
	}

	static function showOverlay(report:String) {
		if (overlay != null) {
			overlay.dispose();
			overlay = null;
		}
		var root = Lib.current;
		if (root == null) throw "Game window is not ready";
		overlay = new CrashOverlay(report);
		root.addChild(overlay);
	}

	static function quarantine() {
		try {
			if (Script.curScript != null) Script.curScript.active = false;
			silenceTree(FlxG.state);
			if (FlxG.sound != null && FlxG.sound.music != null)
				FlxG.sound.music.pause();
		} catch (err:Dynamic) {
			trace('Crash quarantine failed: $err');
		}
	}

	static function silenceTree(state:FlxState) {
		var current = state;
		while (current != null) {
			if (current is MusicBeatState)
				silence((cast current:MusicBeatState).stateScripts);
			else if (current is MusicBeatSubstate)
				silence((cast current:MusicBeatSubstate).stateScripts);

			if (current is PlayState)
				silencePlayState(cast current);

			current = current.subState;
		}
	}

	static function silencePlayState(play:PlayState) {
		silence(play.scripts);
		if (play.strumLines != null) {
			for (line in play.strumLines.members) {
				if (line == null) continue;
				try if (line.vocals != null) line.vocals.pause() catch (_:Dynamic) {}
				if (line.characters == null) continue;
				for (character in line.characters)
					if (character != null) silence(character.scripts);
			}
		}
		try if (play.inst != null) play.inst.pause() catch (_:Dynamic) {}
		try if (play.vocals != null) play.vocals.pause() catch (_:Dynamic) {}
	}

	static function silence(pack:ScriptPack) {
		if (pack == null) return;
		pack.active = false;
		for (script in pack.scripts)
			if (script != null) script.active = false;
	}

	static function describe(error:Dynamic):String {
		if (error == null) return "Unknown error";
		if (Std.isOfType(error, Error))
			return (cast error:Error).message;
		if (Std.isOfType(error, ErrorEvent))
			return (cast error:ErrorEvent).text;
		return Std.string(error);
	}

	static var __rawReport:String;

	#if sys
	public static function dumpToFile():String {
		final now = Date.now();

		final time = DateTools.format(now, "%Y-%m-%d_%H-%M-%S");
		final path = Path.join(["crash-dumps", 'crash_$time.txt']);

		final content = new StringBuf();
		content.add('MOD: ${ModsFolder.currentModFolder}\n');
		content.add('TIME: ${now}\n\n');
		content.add('------------------\n\n');
		content.add(__rawReport);
		CoolUtil.safeSaveFile(path, content.toString());

		return sys.FileSystem.fullPath(path);
	}
	#end

	static function formatReport(message:String, stack:Array<StackItem>):String {
		if (message == null || message.length == 0) message = "Unknown error";
		message = message.split("\r\n").join("\n").split("\r").join("\n");

		var lines = [];
		if (stack != null) for (item in stack) lines.push(formatItem(item));
		var traceText = lines.length == 0 ? "(no stack trace was captured)" : lines.join("\n");
		var report = 'ERROR\n$message\n\nSTACK\n$traceText';
		__rawReport = report;
		if (report.length > 8000) report = report.substr(0, 8000) + "\n...";
		return report;
	}

	static function formatItem(item:StackItem):String {
		return switch (item) {
			case CFunction:
				"Native function";
			case Module(name):
				'Module $name';
			case FilePos(parent, file, line, col):
				if (parent == null) '$file:$line' else switch (parent) {
					case Method(cls, fn): '$cls.$fn():$line';
					case LocalFunction(v): 'local function $v:$line';
					default: '$file:$line';
				}
			case LocalFunction(v):
				'Local function $v';
			case Method(cls, fn):
				'$cls.$fn()';
		}
	}

	static function shortClass(cls:Null<String>):String {
		if (cls == null || cls.length == 0) return "";
		var dot = cls.lastIndexOf(".");
		return dot < 0 ? cls : cls.substr(dot + 1);
	}
}

/**
 * Full-screen crash screen. It animates on its own enter-frame listener so it
 * keeps moving after Flixel updates are paused.
 */
class CrashOverlay extends Sprite {
	static inline var INTRO_TIME:Float = 0.5;

	var pixels:BitmapData;
	var ownsPixels:Bool = false;
	var background:Bitmap;
	var ghostRed:Bitmap;
	var ghostCyan:Bitmap;
	var flash:Shape;
	var scan:Shape;
	var slices:Shape;
	var info:Bitmap;
	var quitButton:CrashButton;
	var resetButton:CrashButton;
	var copyButton:CrashButton;
	#if sys
	var dumpButton:CrashButton;
	#end
	var fullText:String;
	var fieldWidth:Float = -1;
	var fittedHeight:Float = -1;
	var flashW:Float = -1;
	var flashH:Float = -1;
	var elapsed:Float = 0;
	var intro:Float = 0;
	var lastStamp:Float;
	var dismissing:Bool = false;
	var disposed:Bool = false;
	var keyStage:Stage;
    var scrollY:Float = 0;
    var maxScroll:Float = 0;
    var viewHeight:Float = 0;
    var infoScrollRect:Rectangle;
	public function new(report:String) {
		super();
		fullText = report;
		mouseEnabled = true;
		mouseChildren = false;
        infoScrollRect = new Rectangle();
		lastStamp = Timer.stamp();
		build();
		addEventListener(Event.ADDED_TO_STAGE, onAdded);
		addEventListener(Event.ENTER_FRAME, onFrame);
	}

	function loadBackground():BitmapData {
		var path = "assets/images/game/codenameerrorbg.png";
		try {
			var resolved = Paths.image("game/codenameerrorbg");
			if (resolved != null) path = resolved;
		} catch (_:Dynamic) {}
		try {
			if (Assets.exists(path)) return Assets.getBitmapData(path);
		} catch (_:Dynamic) {}
		ownsPixels = true;
		return new BitmapData(16, 16, false, 0xFF14001E);
	}

	function build() {
		pixels = loadBackground();

		background = new Bitmap(pixels, null, true);
		ghostCyan = new Bitmap(pixels, null, true);
		ghostRed = new Bitmap(pixels, null, true);
		ghostCyan.blendMode = BlendMode.ADD;
		ghostRed.blendMode = BlendMode.ADD;
		ghostCyan.transform.colorTransform = new ColorTransform(0.35, 0.85, 1, 1, 0, 40, 80);
		ghostRed.transform.colorTransform = new ColorTransform(1, 0.2, 0.45, 1, 60, 0, 20);

		flash = new Shape();
		scan = new Shape();
		slices = new Shape();
		info = new Bitmap(new BitmapData(1, 1, true, 0), null, false);
		info.smoothing = false;

		mouseChildren = true;

		quitButton = new CrashButton("QUIT GAME", 0xFF6E1F1F, 0xFFB33A3A, function() {
			if (dismissing || elapsed < 0.45) return;
			CrashHandler.quitGame();
		});
		resetButton = new CrashButton("RESET MOD", 0xFF1F3A6E, 0xFF3A5FB3, function() {
			if (dismissing || elapsed < 0.45) return;
			CrashHandler.resetMod();
		});

		copyButton = new CrashButton("COPY LOGS", 0xFF1F6E3A, 0xFF3AB35F, () -> {
			if (dismissing || elapsed < 0.45) return;

			try {
				@:privateAccess Clipboard.generalClipboard.setData(TEXT_FORMAT, CrashHandler.__rawReport);
				copyButton.tempChange('COPIED!!', 1500);
			} catch (err) {
				Logs.trace('Could not save to clipboard: ${err}', ERROR, "CrashHandler");
				copyButton.tempChange("FAILED", 1500);
			}
		});

		#if sys
		dumpButton = new CrashButton("DUMP LOGS", 0xFF5A1F6E, 0xFF9A3AB3, ()->{
			if (dismissing || elapsed < 0.45) return;
			try {
				final path = CrashHandler.dumpToFile();
				Logs.trace('Crash dump saved to: ${path}', SUCCESS, "CrashHandler");
				dumpButton.label = "SAVED!!";
				dumpButton.disabled = true;
			} catch(err) {
				Logs.trace('Could not dump crash logs: $err', ERROR, "CrashHandler");
				dumpButton.tempChange('FAILED', 1500);
			}
		});
		#end

		addChild(background);
		addChild(ghostCyan);
		addChild(ghostRed);
		addChild(flash);
		addChild(scan);
		addChild(slices);
		addChild(info);
		addChild(quitButton);
		addChild(resetButton);
		addChild(copyButton);
		#if sys
		addChild(dumpButton);
		#end
	}

	function onAdded(_) {
		removeEventListener(Event.ADDED_TO_STAGE, onAdded);
		keyStage = stage;
		if (keyStage != null) {
			keyStage.addEventListener(Event.RESIZE, onResize);
			keyStage.addEventListener(KeyboardEvent.KEY_DOWN, onKey, true, 1000);
            keyStage.addEventListener(MouseEvent.MOUSE_WHEEL, onWheel);
		}
		place();
	}

	function onResize(_) place();

	function onKey(e:KeyboardEvent) {
		if (dismissing || elapsed < 0.45) return;
		switch (e.keyCode) {
			case Keyboard.UP: if (maxScroll > 0) scrollY = Math.max(0, scrollY - 40);
			case Keyboard.DOWN: if (maxScroll > 0) scrollY = Math.min(maxScroll, scrollY + 40);
		}
	}

	function onWheel(e:MouseEvent) {
		if (dismissing || elapsed < 0.45 || maxScroll <= 0) return;
		scrollY -= e.delta * 30;
		if (scrollY < 0) scrollY = 0;
		if (scrollY > maxScroll) scrollY = maxScroll;
	}

	public function dismiss() {
		dismissing = true;
	}

	function onFrame(_) {
		var now = Timer.stamp();
		var dt = now - lastStamp;
		lastStamp = now;
		if (dt < 0 || dt > 0.05) dt = 1 / 60;
		elapsed += dt;

		if (dismissing) {
			alpha -= dt / 0.28;
			if (alpha <= 0) dispose();
			return;
		}

		if (intro < 1) intro = Math.min(1, intro + dt / INTRO_TIME);
		place();
	}

	function bake(textW:Float, maxH:Float):BitmapData {
		var message = fullText;
		var size = 22;
		var result:BitmapData = null;
		try {
			while (true) {
				var label = new FlxText(0, 0, Std.int(textW), message, size);
				label.setFormat(Paths.font("MPLUS1Code-Regular.ttf"), size, 0xFFFFFFFF, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, 0xFF000000);
				label.borderSize = 2;
				label.antialiasing = false;
                var textHeight = label.height;
                var tooTall = textHeight > maxH && size > 14;

                if ((!tooTall || size <= 14) && label.graphic != null && label.graphic.bitmap != null)
                    result = label.graphic.bitmap.clone();
                label.destroy();
                if (!tooTall || size <= 14) break;
                size -= 2;

			}
		} catch (err:Dynamic) {
			trace('Could not draw crash text: $err');
		}
		if (result == null)
			result = new BitmapData(Std.int(textW), 40, true, 0x00000000);
		return result;
	}

	function place() {
		var w = stage != null ? stage.stageWidth : Lib.current != null && Lib.current.stage != null ? Lib.current.stage.stageWidth : 1280;
		var h = stage != null ? stage.stageHeight : Lib.current != null && Lib.current.stage != null ? Lib.current.stage.stageHeight : 720;
		// there was a dead code in here what the fuck is a (w < 2) if you already set the fallback in the variable itself???
		var ease = 1 - Math.pow(1 - intro, 3);
		var breathe = 1 + Math.sin(elapsed * 1.5) * 0.006;
		var glitching = (elapsed % 2.8) > 2.55;
		var zoom = (1 + (1 - ease) * 0.07) * breathe;
		var bw = pixels.width <= 0 ? 1 : pixels.width;
		var bh = pixels.height <= 0 ? 1 : pixels.height;
		var scaleX = (w / bw) * zoom;
		var scaleY = (h / bh) * zoom;
		var glitchX = glitching ? (Math.random() * 16 - 8) : 0;

		background.scaleX = ghostRed.scaleX = ghostCyan.scaleX = scaleX;
		background.scaleY = ghostRed.scaleY = ghostCyan.scaleY = scaleY;
		background.x = (w - bw * scaleX) / 2 + glitchX;
		background.y = (h - bh * scaleY) / 2;
		var fringe = Math.sin(elapsed * 3) * 7 + (glitching ? 6 : 0);
		ghostRed.x = background.x + fringe;
		ghostRed.y = background.y;
		ghostCyan.x = background.x - fringe;
		ghostCyan.y = background.y;
		ghostRed.alpha = (glitching ? 0.55 : 0.22) * ease;
		ghostCyan.alpha = (glitching ? 0.45 : 0.18) * ease;

		if (flashW != w || flashH != h) {
			flash.graphics.clear();
			flash.graphics.beginFill(0xFFFF1744);
			flash.graphics.drawRect(0, 0, w, h);
			flash.graphics.endFill();
			flashW = w;
			flashH = h;
		}
		flash.alpha = (1 - ease) * 0.7;

		scan.graphics.clear();
		scan.graphics.beginFill(0xFFFFFF, 0.16);
		scan.graphics.drawRect(0, (elapsed * 220) % h, w, 8);
		scan.graphics.endFill();

		slices.graphics.clear();
		if (glitching) {
			slices.graphics.beginFill(0xFFFF2A6A, 0.28);
			for (i in 0...4)
				slices.graphics.drawRect(Math.random() * 30 - 15, Math.random() * h, w, 4 + Math.random() * 16);
			slices.graphics.endFill();
		}

		var textW = Math.min(w * 0.78, 1000);
		if (textW < 200) textW = w * 0.9;
		var maxH = h * 0.72;
		if (fieldWidth != textW || fittedHeight != h) {
			fieldWidth = textW;
			fittedHeight = h;
			var previous = info.bitmapData;
			info.bitmapData = bake(textW, maxH);
			if (previous != null) previous.dispose();
            if (info.bitmapData != null) {
                viewHeight = Math.min(maxH, info.bitmapData.height);
                maxScroll = Math.max(0, info.bitmapData.height - viewHeight);
            } else {
                viewHeight = maxH;
                maxScroll = 0;
            }
            scrollY = 0;
		}

        var hover = Math.sin(elapsed * 1.5) * 5;
        info.alpha = ease;
        info.x = (w - info.width) / 2;

        if (maxScroll > 0) {
            info.y = (h - viewHeight) / 2 + hover;
            infoScrollRect.setTo(0, scrollY, info.width, viewHeight);
            info.scrollRect = infoScrollRect;
        } else {
            info.y = (h - info.height) / 2 + hover;
            info.scrollRect = null;
        }

		#if REGION /** button positioning **/
		final btns = [copyButton, resetButton, quitButton];
		#if sys
		btns.insert(1, dumpButton);
		#end

		final gap:Float = 20, margin:Float = 16;
		final rowGap = quitButton.height + 10;

		inline function __rowWidth(v:Int, offset:Int) {
			var width = gap*(offset-1);
			for(i in v...v+offset) { // couldn't i just use Lambda.fold here?
				width += btns[i].width;
			}
			return width;
		}

		final cols = __rowWidth(0, btns.length) <= w - margin * 2 ? btns.length : 2;
		final rowsIGuess = Math.ceil(btns.length / cols);

		final textHeight = maxScroll > 0 ? viewHeight : info.height;
		final startingY = FlxMath.bound(info.y+ textHeight + 24, null, h - margin -(rowsIGuess * rowGap - 10));

		var x = 0.0;
		for (i => btn in btns)
		{
			// yes
			if ((i % cols) == 0)
			{
				final __width = __rowWidth(i, Std.int(Math.min(cols, btns.length - i)));
				x = (w - __width) / 2;
			}

			btn.x = x;
			btn.y = startingY + Std.int(i / cols) * rowGap;
			btn.alpha = ease;
			x += btn.width + gap;
		}
		#end
	}

	public function dispose() {
		if (disposed) return;
		disposed = true;
		removeEventListener(Event.ENTER_FRAME, onFrame);
		removeEventListener(Event.ADDED_TO_STAGE, onAdded);
		if (keyStage != null) {
			keyStage.removeEventListener(Event.RESIZE, onResize);
			keyStage.removeEventListener(KeyboardEvent.KEY_DOWN, onKey, true);
            keyStage.removeEventListener(MouseEvent.MOUSE_WHEEL, onWheel);
			keyStage = null;
		}
		if (parent != null) parent.removeChild(this);
		if (ownsPixels && pixels != null) pixels.dispose();
		CrashHandler.clearOverlay(this);
	}
}

// some crash buttonings
class CrashButton extends Sprite {
	static inline var PAD_X:Float = 18;
	static inline var PAD_Y:Float = 10;
	static inline var DISABLED_COLOR:Int = 0xFF3A3A3A;

	var bg:Shape;
	var baseColor:Int;
	var hoverColor:Int;
	var boxW:Float;
	var boxH:Float;

	var labelBitmap:Bitmap;

	public var disabled(default, set):Bool = false;
	@:noCompletion inline function set_disabled(v:Bool) {
		disabled = v;
		buttonMode = !v;
		labelBitmap.alpha = v ? .45 : 1;
		drawBg(v ? DISABLED_COLOR: baseColor);
		return v;
	}

	public function new(text:String, baseColor:Int, hoverColor:Int, callback:Void->Void) {
		super();
		this.baseColor = baseColor;
		this.hoverColor = hoverColor;

		// 6 years in haxe and ive never ever dealt with this, EVER.
		bg = new Shape();
		addChild(bg);
		labelBitmap = new Bitmap(null,null,false);
		addChild(labelBitmap);

		var labelField = bakeLabel(text);
		boxW = labelField.width + PAD_X * 2;
		boxH = labelField.height + PAD_Y * 2;
		if(labelField != null) labelField.dispose();
		label = text;
		drawBg(baseColor);

		buttonMode = true;
		mouseChildren = false;
		addEventListener(MouseEvent.CLICK, function(e) {
			e.stopImmediatePropagation();
			if(!disabled) callback();
		});
		addEventListener(MouseEvent.MOUSE_OVER, (_) -> if(!disabled) drawBg(hoverColor));
		addEventListener(MouseEvent.MOUSE_OUT, (_) -> if(!disabled) drawBg(baseColor));
	}

	var tempTimer:Timer;
	var oldLabel:String;
	public function tempChange(text:String, ms:Int) {
		if(tempTimer!=null) tempTimer.stop();
		else oldLabel = label;

		label = text;
		tempTimer = Timer.delay(()->{
			label = oldLabel;
			tempTimer = null;
		}, ms);
	}

	public var label(default, set):String;
	@:noCompletion function set_label(v:String) {
		final data = bakeLabel(v);
		if (data == null) return label = v;
		final prev = labelBitmap.bitmapData;
		labelBitmap.bitmapData = data;
		if (prev != null) prev.dispose(); // cleanup
		labelBitmap.x = (boxW - data.width) / 2;
		labelBitmap.y = (boxH - data.height) / 2;
		return label = v; // so...
	}

	function bakeLabel(text:String) {
		final field = new FlxText(0, 0, 0, text, 20);
		field.setFormat(Paths.font("MPLUS1Code-Regular.ttf"), 20, 0xFFFFFFFF, FlxTextAlign.LEFT, FlxTextBorderStyle.OUTLINE, 0xFF000000);
		field.borderSize = 2;
		field.antialiasing = false;
		field.drawFrame(true);

		var res:BitmapData = null;
		if(field.graphic != null && field.graphic.bitmap != null) {
			res = field.graphic.bitmap.clone();
		}
		field.destroy();

		return res;
	}

	function drawBg(color:Int) {
		// tHIS fucking TOOK me 20 minutes, im sorry
		bg.graphics.clear();
		bg.graphics.beginFill(color, 0.85);
		bg.graphics.lineStyle(2, 0xFFFFFFFF, disabled ? .2 : 0.6);
		bg.graphics.drawRoundRect(0, 0, boxW, boxH, 8);
		bg.graphics.endFill();
	}
}

package funkin.backend.system.updating;

import flixel.math.FlxRect;
import flixel.sound.FlxSound;
import flixel.ui.FlxBar;
import funkin.backend.FunkinText;
import funkin.backend.shaders.FunkinShader;
import funkin.backend.system.updating.UpdateUtil.UpdateCheckCallback;
import funkin.menus.TitleState;

import funkin.backend.system.net.FileDownloaderURL.DownloadProgress;

import funkin.backend.system.updating.AsyncUpdater.UpdateStep;

class UpdateScreen extends MusicBeatState {
	public static var STEPS:Int = 3;

	public var updater:AsyncUpdater;

	public var progressBar:FlxBar;
	public var bf:FlxSprite;

	public var done(get, never):Bool;
	public function get_done():Bool { return (updater != null) && updater.updateStep == UpdateStep.COMPLETE; }

	public var elapsedTime:Float = 0;
	public var lerpSpeed:Float = 0;
	public var overSound:FlxSound;

	public var generalProgress:FunkinText;
	public var partProgress:FunkinText;

	public var rainbowShader:FunkinShader;

	public function new(check:UpdateCheckResult) {
		super(false);
		updater = new AsyncUpdater(check.releases[0]);
	}

	private var progs:Array<DownloadProgress> = [];
	private var totalBytes:Int = 1;
	private var bytesLoaded(get, never):Int;
	private function get_bytesLoaded():Int {
		var value:Int = 0;
		for (prog in progs) value += prog.bytesLoaded;
		return value;
	}

	public override function create() {
		super.create();

		progressBar = new FlxBar(0, FlxG.height - 75, LEFT_TO_RIGHT, FlxG.width, 75);
		progressBar.createGradientBar([0xFF000000], [0xFF000000, 0xFF111111, 0xFF222222, 0xFF444444, 0xFF888888, -1], 1, 90);
		progressBar.setRange(0, STEPS);
		add(progressBar);

		bf = new FlxSprite();
		bf.antialiasing = true;
		bf.frames = Paths.getFrames("menus/update/bf");
		bf.animation.addByPrefix("loading", "", 0, false);
		bf.animation.addByPrefix("loading-anim", "", 24, false);
		bf.animation.play("loading");
		bf.screenCenter();
		add(bf);

		partProgress = new FunkinText(0, progressBar.y, FlxG.width, "-\n-", 20);
		partProgress.y -= partProgress.height;
		partProgress.alignment = CENTER;
		add(partProgress);

		generalProgress = new FunkinText(0, partProgress.y - 10, FlxG.width, "", 32);
		generalProgress.y -= generalProgress.height;
		generalProgress.alignment = CENTER;
		add(generalProgress);

		overSound = FlxG.sound.load(Paths.sound(Flags.DEFAULT_GAMEOVEREND_SOUND));

		for (loader in updater.downloaders) {
			loader.onStart.addOnce((prog) -> progs.push(prog));
			loader.onProgress.addOnce((prog) -> totalBytes += prog.bytesTotal);
		}

		updater.execute();

		FlxG.camera.addShader(rainbowShader = FunkinShader.fromFile("engine/updaterShader"));

		DiscordUtil.call("onMenuLoaded", ["Update Screen"]);
	}


	private var bfRect:FlxRect = FlxRect.get();
	public override function update(elapsed:Float) {
		super.update(elapsed);

		elapsedTime += elapsed;
		rainbowShader.hset("elapsed", elapsedTime / 3);
		rainbowShader.hset("strength", (elapsedTime >= 3) ? 1 : Math.sqrt(elapsedTime / 3));

		progressBar.y = FlxG.height - (65 + (Math.sin(elapsedTime * Math.PI / 2) * 10));

		if (done) return complete();

		updater.update(elapsed);

		var updateInt:Int = cast updater.updateStep;
		progressBar.value = updateInt;
		generalProgress.text = TU.translate('updateScreen.general-${updateInt+1}');
		partProgress.text = TU.translate('updateScreen.part-${updateInt+1}');
		switch(updater.updateStep) {
			case UpdateStep.DOWNLOADING:
				progressBar.value += (bytesLoaded / totalBytes);
			case UpdateStep.EXTRACTING:
				var allPercent:Float = 0;
				for (zip in updater.zipProgress) allPercent += zip.percentage;
				progressBar.value += (allPercent / updater.zipProgress.length);
			default: //
		}
		generalProgress.text += ' (${updater.updateStep}/$STEPS)';

		bfRect.set(0, (1 - (progressBar.value / STEPS)) * bf.frameHeight, bf.frameWidth, 0);
		bfRect.height = bf.frameHeight - bfRect.y;

		bf.clipRect = bfRect;
		bf.alpha = (progressBar.value / STEPS);
	}

	private function complete() {
		// update is done, play bf's anim
		FlxG.sound.music.stop();
		overSound.play();

		generalProgress.visible = partProgress.visible = false;

		bf.animation.curAnim.frameRate = 24;
		bf.animation.play("loading-anim", true, false, 1);
		bf.alpha = 1;

		FlxG.camera.fade(0xFF000000, overSound.length / 1000, false, function() {
			if (updater.executableReplaced) {
				var name:String = Sys.programPath().split("\\").pop();
				#if windows
				// the executable has been replaced, restart the game entirely
				Sys.command('start /B $name');
				#else
				// We have to make the new executable allowed to execute
				// before we can execute it!
				Sys.command('chmod +x ./$name && ./$name');
				#end
				openfl.system.System.exit(0);
			} else {
				// assets update, switch back to TitleState.
				FlxG.switchState(new TitleState());
			}
		});
		bf.clipRect = null;
	}
}

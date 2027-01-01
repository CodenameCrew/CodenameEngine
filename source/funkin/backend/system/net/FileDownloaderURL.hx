package funkin.backend.system.net;

import flixel.util.FlxSignal;

import openfl.events.IOErrorEvent;
import openfl.events.ErrorEvent;
import openfl.events.Event;
import openfl.events.ProgressEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLStream;
import openfl.net.URLRequest;

import openfl.utils.ByteArray;

import openfl.Lib;

import funkin.backend.utils.ZipUtil.ZipProgress;

class FileDownloaderURL extends URLLoader {
	public var onStart:FlxTypedSignal<DownloadProgress -> Void> = new FlxTypedSignal<DownloadProgress -> Void>();
	public var onProgress:FlxTypedSignal<DownloadProgress -> Void> = new FlxTypedSignal<DownloadProgress -> Void>();
	public var onComplete:FlxTypedSignal<ByteArray -> Void> = new FlxTypedSignal<ByteArray -> Void>();

	public var progress:DownloadProgress = new DownloadProgress();

	public var url:String = "";

	override public function new(format:URLLoaderDataFormat = BINARY) {
		super();
		this.dataFormat = format;
	
		this.addEventListener(Event.OPEN, (e) -> {
			this.progress.step = DOWNLOADING;
			this.onStart.dispatch(this.progress);
		});
		this.addEventListener(ProgressEvent.PROGRESS, function(e) {
			this.progress.bytesLoaded = Std.int(e.bytesLoaded);
			this.progress.bytesTotal = Std.int(e.bytesTotal);
			this.onProgress.dispatch(progress);
		});
		this.addEventListener(Event.COMPLETE, complete);
	}

	private function complete(e:Event) {
		var data:ByteArray = new ByteArray();
		this.data.readBytes(data, 0, this.data.length - this.data.position);

		this.progress.step = COMPLETE;
		this.progress.done = true;
		this.onComplete.dispatch(data);
	}

	public function start(_url:String) {
		if (!this.progress.done) return;
		this.url = _url;
		progress.reset();
		this.load(new URLRequest(this.url));
	}

}

class DownloadProgress {
	public var step:DownloadStep = PREPARING;

	public var bytesLoaded:Int = 0;
	public var bytesTotal:Int = 1;

	public var done:Bool = true;

	public function new() {}
	public function reset() {
		this.step = PREPARING;

		this.bytesLoaded = 0;
		this.bytesTotal = 1;

		this.done = false;
	}
}

enum abstract DownloadStep(Int) {
	var PREPARING = 0;
	var DOWNLOADING = 1;
	var COMPLETE = 2;
}


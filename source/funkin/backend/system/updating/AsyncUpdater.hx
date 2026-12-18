package funkin.backend.system.updating;

import funkin.backend.system.net.FileDownloaderURL;

import funkin.backend.system.github.GitHubAsset;
import funkin.backend.system.github.GitHubRelease;
import funkin.backend.utils.ZipUtil;

import openfl.Lib;
import openfl.events.Event;
import openfl.events.ProgressEvent;
import openfl.net.URLLoader;
import openfl.net.URLRequest;
import openfl.utils.ByteArray;

import sys.FileSystem;
import sys.io.File;
import sys.io.FileOutput;

import haxe.io.Path;


class AsyncUpdater {
	public function new(release:GitHubRelease, ?file_names:Array<UpdaterExport>) {
		this.release = release;
		this.files_to_download = file_names ?? [{
				assetName: '${Flags.UPDATER_FILE_NAME}-assets.zip',
				func: updateAssets
			}, {
				assetName: executableGitHubName,
				func: (_path:String, name:String) -> {
					if (!FileSystem.exists('$_path$name')) return;
					var progPath = Sys.programPath();
					var bakFile = '${Path.withoutExtension(progPath)}.bak';
					if (FileSystem.exists(bakFile)) FileSystem.deleteFile(bakFile);
					FileSystem.rename(progPath, bakFile);
					FileSystem.rename('$_path$name', progPath);
					executableReplaced = true;
				}
			}
		];

		for (i in files_to_download) downloaders.push(new FileDownloaderURL());

		FileSystem.createDirectory(path);
	}

	private function updateAssets(_path:String, name:String) {
		var updatePath:String = './${Path.withoutExtension(name)}/';
		if (!FileSystem.exists(updatePath)) return;
		function daFolder(source:String, dest:String):Void {
			if (!FileSystem.exists(dest)) FileSystem.createDirectory(dest);
			
			for (item in FileSystem.readDirectory(source)) {
				var src = '$source/$item'; 
				var dst = '$dest/$item'; 

				if (FileSystem.isDirectory(src)) {
					daFolder(src, dst);

					FileSystem.deleteDirectory(src);
				} else {
					FileSystem.rename(src, dst);
					if (FileSystem.exists(dst)) FileSystem.deleteFile(dst);
				}
			}
		}
		daFolder(updatePath, "./assets/");
		FileSystem.deleteFile(updatePath);
	}

	public var executableReplaced:Bool = false;

	// unused ig
	public static var target(get, never):String;
	public static function get_executableGitHubName():String {
		var target:String = #if windows "windows.exe" #end
							#if mac "mac" #end
							#if linux "linux" #end;
		#if HXCPP_ARM64 
		return '$target-arm64';
		#else
		return target;
		#end
	}
	public static var executableGitHubName(get, never):String;
	public static function get_executableGitHubName():String { return '${Flags.UPDATER_FILE_NAME}-$target'; }

	public var files_to_download:Array<UpdaterExport>;
	public var release:GitHubRelease;
	public var assets(get, never):Array<GitHubAsset>;
	public function get_assets():Array<GitHubAsset> { return release.assets; }

	private var path:String = #if windows '${Sys.getEnv("TEMP")}\\Codename Engine\\Updater\\'; #else '.temp/updater/'; #end
	
	public var downloaders:Array<FileDownloaderURL> = [];
	public var zipProgress:Array<ZipProgress> = [];

	public var updateStep:UpdateStep = PREPARING;

	public function execute() {
		var names:Array<String> = [for (i in files_to_download) i.assetName];
		var download_assets:Array<GitHubAsset> = assets.filter((e) -> return names.contains(e.name));
		
		var completed:Int = 0;
		updateStep = DOWNLOADING;
		for (idx=>asset in download_assets) {
			var url = asset.browser_download_url;
			var download:FileDownloaderURL = downloaders[idx];
			download.onComplete.add((data:ByteArray) -> {
				var fileOutput:FileOutput = File.write('$path${asset.name}', true);
				fileOutput.writeBytes(data, 0, data.length);
				fileOutput.flush();
				fileOutput.close();

				completed++;
				if (completed >= download_assets.length) extract();
			});
			download.start(url);
		}
	}

	public function extract() {
		for (data in files_to_download) {
			if (Path.extension(data.assetName) != "zip") continue;
			zipProgress.push(ZipUtil.uncompressZipAsync(ZipUtil.openZip('$path${data.assetName}'), "./"));
		}
		updateStep = EXTRACTING;
	}
	
	public function update(elapsed:Float) {
		switch(updateStep) {
			case UpdateStep.EXTRACTING: if (![for (i in zipProgress) i.done].contains(false)) finish();
			default: //
		}
	}

	public function finish() {
		for (data in files_to_download) data?.func(this.path, data.assetName);
		updateStep = COMPLETE;
	}
}

typedef UpdaterExport = {
	var assetName:String;
	var func:String -> String -> Void;
}

enum abstract UpdateStep(Int) {
	var PREPARING = 0;
	var DOWNLOADING = 1;
	var EXTRACTING = 2;
	var COMPLETE = 3;
}

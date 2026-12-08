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
				assetName: '${Flags.UPDATER_UPDATE_FILE_NAME}-assets',
				destPath: "./"
			}, {
				assetName: executableName,
				destPath: "./"
			}
		];

		FileSystem.createDirectory(path);
	}
	
	public static var executableName(get, never):String;
	public static function get_executableName():String  {
		var target:String = #if windows "Windows" #end
							#if mac "Mac" #end
							#if linux "Linux" #end;
		return '${Flags.UPDATER_FILE_NAME}-$target';
	}

	// unused ig
	public static var executableGitHubName(get, never):String;
	public static function get_executableGitHubName():String {
		var target:String = #if windows "windows.exe" #end
							#if mac "mac" #end
							#if linux "linux" #end;
		return '${Flags.UPDATER_UPDATE_FILE_NAME}-$target';
	}

	public var files_to_download:Array<UpdaterExport>;
	public var release:GitHubRelease;
	public var assets(get, never):Array<GitHubAsset>;
	public function get_assets():Array<GitHubAsset> { return release.assets; }

	public var progress:UpdaterProgress = new UpdaterProgress();
	private var path:String = #if windows '${Sys.getEnv("TEMP")}\\Codename Engine\\Updater\\'; #else '.temp/updater/'; #end
	public var executableReplaced:Bool = false;

	// public var lastTime:Float = 0;
	// public var oldBytesLoaded:Float = 0;

	public function execute() {
		var names:Array<String> = [for (i in files_to_download) i.assetName];
		var download_assets:Array<GitHubAsset> = assets.filter((e) -> return names.contains(Path.withoutExtension(e.name)));
		
		var completed:Int = 0;
		for (asset in download_assets) {
			var url = asset.browser_download_url;
			var download:FileDownloaderURL = new FileDownloaderURL();
			// download.onStart.add(() -> trace('start'));
			// download.onProgress.add((prog) -> { });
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
			unZip('$path${data.assetName}.zip', '${path}test/');
		}
	}

	public function unZip(path:String, destFolder:String = "./") {
		var reader = ZipUtil.openZip(path);
		var zip = ZipUtil.uncompressZipAsync(reader, destFolder);

		// FileSystem.deleteFile(path);
		// if (executableReplaced = FileSystem.exists('$path$executableName')) {
		// 	progress.curFile = files.length;
		// 	progress.curFileName = executableName;

		// 	var progPath = Sys.programPath();
		// 	var bakFile = '${Path.withoutExtension(progPath)}.bak';
		// 	if (FileSystem.exists(bakFile)) FileSystem.deleteFile(bakFile);
		// 	FileSystem.rename(progPath, bakFile);
		// 	FileSystem.rename('$path$executableName', progPath);
		// }
	}
}

typedef UpdaterExport = {
	var assetName:String;
	var destPath:String;
}

class UpdaterProgress {
	public var step:UpdaterStep = PREPARING;
	public var curFile:Int = 0;
	public var files:Int = 0;
	public var bytesLoaded:Float = 0;
	public var bytesTotal:Float = 0;
	public var downloadSpeed:Float = 0;
	public var curFileName:String = "";
	public var done:Bool = false;
	public var curZipProgress:ZipProgress = new ZipProgress();

	public function new() {}
}

enum abstract UpdaterStep(Int) {
	var PREPARING = 0;
	var DOWNLOADING_ASSETS = 1;
	var DOWNLOADING_EXECUTABLE = 2;
	var INSTALLING = 3;
}

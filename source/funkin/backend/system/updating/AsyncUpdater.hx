package funkin.backend.system.updating;

import funkin.backend.system.github.GitHubAsset;
import funkin.backend.system.github.GitHubRelease;
import funkin.backend.system.net.FileDownloaderURL;
import funkin.backend.utils.ZipUtil;
import haxe.io.Path;
import openfl.utils.ByteArray;
import sys.FileSystem;
import sys.io.File;
import sys.io.FileOutput;


class AsyncUpdater {
	private var path:String = #if windows '${Sys.getEnv("TEMP")}\\Codename Engine\\Updater\\'; #else '.temp/updater/'; #end

	public function new(release:GitHubRelease, ?file_names:Array<UpdaterExport>) {
		this.release = release;
		this.files_to_download = file_names ?? [{
				assetName: '${Flags.UPDATER_FILE_NAME}-assets.zip',
				extractTo: "./",
				func: null
			}, {
				assetName: executableGitHubName,
				extractTo: '$path${Path.withoutExtension(executableGitHubName)}/',
				func: replaceBins
			}
		];

		for (i in files_to_download) downloaders.push(new FileDownloaderURL());

		// whatever is left from a previous update that failed or was interrupted (%TEMP% is never cleaned on windows)
		// would be extracted and applied as if it came from this release  - Nex
		CoolUtil.deleteFolder(path, true);
		FileSystem.createDirectory(path);
	}

	public static inline var BACKUP_FOLDER:String = ".update-backup";
	public static var PROTECTED_FOLDERS:Array<String> = ["mods", "addons"];

	private function replaceBins(_path:String, name:String) {
		var extractedDir = '$_path${Path.withoutExtension(name)}/';
		if (!FileSystem.exists(extractedDir)) return;

		var progPath = Sys.programPath();
		var progDir = Path.directory(progPath);

		var swaps:Array<UpdateSwap> = [];
		var hasExe = false;
		for (rel in listFiles(extractedDir)) {
			if (PROTECTED_FOLDERS.contains(rel.split("/")[0])) continue;

			var isExe = (rel == #if windows "CodenameEngine.exe" #else "CodenameEngine" #end);
			if (isExe) hasExe = true;
			swaps.push({src: Path.join([extractedDir, rel]), dst: isExe ? progPath : Path.join([progDir, rel]), rel: rel});
		}

		var backupDir = Path.join([Path.directory(Sys.programPath()), BACKUP_FOLDER]);
		var backedUp:Array<UpdateSwap> = [];
		var touched:Array<String> = [];  // destinations
		#if !windows
		var executables:Array<String> = [];
		#end
		try {
			CoolUtil.deleteFolder(backupDir);  // leftovers, again, in case  - Nex

			for (swap in swaps) {
				if (!FileSystem.exists(swap.dst)) continue;
				#if !windows
				if (isExecutable(swap.dst)) executables.push(swap.dst);
				#end
				var bak = Path.join([backupDir, swap.rel]);
				var dir = Path.directory(bak);
				if (dir != "" && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);
				FileSystem.rename(swap.dst, bak);
				backedUp.push(swap);
			}
			for (swap in swaps) {
				var dir = Path.directory(swap.dst);
				if (dir != "" && !FileSystem.exists(dir)) FileSystem.createDirectory(dir);  // my head is starting to hurt, god fucking shit  - Nex
				touched.push(swap.dst);
				try FileSystem.rename(swap.src, swap.dst)
				catch (_) {  // whether %TEMP% or .temp are on a different drive than the game  - Nex
					File.copy(swap.src, swap.dst);
					FileSystem.deleteFile(swap.src);
				}
				#if !windows
				// fuckass haxe can't read executable bits ofc  - Nex
				if ((swap.dst == progPath || executables.contains(swap.dst)) && !isExecutable(swap.dst) && Sys.command("chmod", ["+x", swap.dst]) != 0)  // drives like exfat have no permissions  - Nex
					throw 'chmod +x failed for ${swap.dst}';
				#end
			}

			executableReplaced = hasExe;
		} catch (e) {  // in whatever fucking case  - Nex
			Logs.error('Could not install the update, restoring the old files: $e');
			for (dst in touched) try if (FileSystem.exists(dst)) FileSystem.deleteFile(dst)
			catch (err) Logs.error('Could not remove $dst: $err');
			for (swap in backedUp) try FileSystem.rename(Path.join([backupDir, swap.rel]), swap.dst)
			catch (err) Logs.error('Could not restore ${swap.dst}: $err');
			executableReplaced = false;
		}
	}

	#if !windows
	private function isExecutable(path:String):Bool return (FileSystem.stat(path).mode & 0x49) != 0;  // 0o111 means executable by anyone  - Nex
	#end

	private function listFiles(root:String, rel:String = ""):Array<String> {
		var files:Array<String> = [];
		for (name in FileSystem.readDirectory(rel == "" ? root : Path.join([root, rel]))) {
			var relPath = (rel == "") ? name : '$rel/$name';
			if (FileSystem.isDirectory(Path.join([root, relPath]))) for (f in listFiles(root, relPath)) files.push(f);
			else files.push(relPath);
		}
		return files;
	}

	public var executableReplaced:Bool = false;

	public static var target(get, never):String;
	public static function get_target():String {
		var target:String = #if windows "windows" #elseif mac "mac" #elseif linux "linux" #end;
		#if (!mac && HXCPP_ARM64)  // mac doesnt need the arm64 one as it has the universal one  - Nex
		return '$target-arm64';
		#else
		return target;
		#end
	}
	public static var executableGitHubName(get, never):String;
	public static function get_executableGitHubName():String return '${Flags.UPDATER_FILE_NAME}-$target.zip';

	public var files_to_download:Array<UpdaterExport>;
	public var release:GitHubRelease;
	public var assets(get, never):Array<GitHubAsset>;
	public function get_assets():Array<GitHubAsset> { return release.assets; }

	public var downloaders:Array<FileDownloaderURL> = [];
	public var zipProgress:Array<ZipProgress> = [];

	public var updateStep:UpdateStep = PREPARING;

	public function execute() {
		var names:Array<String> = [for (i in files_to_download) i.assetName];
		var download_assets:Array<GitHubAsset> = assets.filter((e) -> return names.contains(e.name));

		var completed:Int = 0;
		updateStep = DOWNLOADING;

		if (download_assets.length <= 0) {
			Logs.warn('The release has none of the update files (${names.join(", ")}), nothing to download.');
			extract();
			return;
		}

		for (idx => asset in download_assets) {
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
			var zipPath = '$path${data.assetName}';
			if (!FileSystem.exists(zipPath)) continue;
			zipProgress.push(ZipUtil.uncompressZipAsync(ZipUtil.openZip(zipPath), data.extractTo ?? '$path${Path.withoutExtension(data.assetName)}/'));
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
		for (data in files_to_download) if (data?.func != null) data.func(this.path, data.assetName);
		updateStep = COMPLETE;
	}
}

typedef UpdaterExport = {
	var assetName:String;
	@:optional var extractTo:String;
	var func:Null<String -> String -> Void>;
}

enum abstract UpdateStep(Int) {
	var PREPARING = 0;
	var DOWNLOADING = 1;
	var EXTRACTING = 2;
	var COMPLETE = 3;
}

typedef UpdateSwap = {
	var src:String;  // the new extracted files
	var dst:String;  // destination
	var rel:String;  // its path inside the zip
}

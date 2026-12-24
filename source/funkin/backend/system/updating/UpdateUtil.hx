package funkin.backend.system.updating;

import funkin.backend.system.github.GitHub;
import funkin.backend.system.github.GitHubRelease;
import funkin.backend.system.macros.GitCommitMacro;
import funkin.backend.system.Logs;

import lime.app.Application;

import haxe.io.Path;


#if (target.threaded)
#if ALLOW_MULTITHREADING
import funkin.backend.utils.ThreadUtil;
#end
import sys.thread.Thread;
import sys.thread.Mutex;
#end
import sys.FileSystem;

import funkin.backend.system.Logs;

class UpdateUtil {
	public static var CHECK_UPDATES_EVERY:Int = (60 * 60 * 1000); // 1 hour in milliseconds
	
	private static var lastUpdateCheck:UpdateCheckResult = null;

	#if (target.threaded)
	private static var mutex:Mutex;
	#end

	public static function init() {
		// deletes old bak file if it exists
		#if sys
		var bakPath = '${Path.withoutExtension(Sys.programPath())}.bak';
		if (FileSystem.exists(bakPath)) FileSystem.deleteFile(bakPath);
		#end
		lastUpdateCheck = {
			success: false,
			needsUpdate: false,
			releases: [],
			date: Date.fromTime(0),
			error: null,
			versionTag: "???"
		};
		#if (target.threaded)
		mutex = new Mutex();
		#end
	}

	private static inline function __shouldCheck(force:Bool = false):Bool {
		if (!Options.allowUpdates) return false;
		return force || (Date.now().getTime() - lastUpdateCheck.date.getTime() > CHECK_UPDATES_EVERY);
	}

	//
	@:dox(hide) private static function __checkForUpdates(allowRC:Bool = false, force:Bool = false, ?callback:UpdateCheckResult -> Void):Void {
		inline function finish() {
			if (callback != null) callback(lastUpdateCheck);
			#if (target.threaded) mutex.release(); #end
		}
		try {
			#if (target.threaded)
			if (!mutex.tryAcquire()) mutex.acquire();
			#end
			if (!__shouldCheck(force)) {
				lastUpdateCheck.success = true;
				lastUpdateCheck.needsUpdate = false;
				return finish();
			}
			
			lastUpdateCheck.date = Date.now();

			lastUpdateCheck.releases = getReleases(allowRC);
			if (lastUpdateCheck.releases.length <= 0) return finish();
			var latestRelease:GitHubRelease = lastUpdateCheck.releases[0];

			lastUpdateCheck.success = true;
			lastUpdateCheck.error = null;
			lastUpdateCheck.versionTag = latestRelease.tag_name;

			// If we have the same commit hash as the release we are getting... safe to say we are up-to-date.
			// We also check if the latest release tag
			var latestTag:String = (allowRC) ? GitCommitMacro.releaseTags.pop().tag : GitCommitMacro.releaseTags.filter((data) -> return !data.tag.contains('-rc')).pop().tag;
			lastUpdateCheck.needsUpdate = (
				latestRelease.target_commitish != GitCommitMacro.commitHashLong &&
				latestRelease.tag_name != latestTag
			);
		} catch (e:Dynamic) {
			lastUpdateCheck.date = Date.now();
			lastUpdateCheck.success = lastUpdateCheck.needsUpdate = false;
			lastUpdateCheck.error = e.toString();
			lastUpdateCheck.releases = []; // in case we had a successful check, we shouldn't keep the og reference.
		}

		finish();
	}

	public static function check(allowRC:Bool = false, force:Bool = false, ?callback:UpdateCheckResult -> Void):Void {
		if (!__shouldCheck(force)) return callback(lastUpdateCheck);
		#if (target.threaded)
		Thread.create(__checkForUpdates.bind(allowRC, force, callback));
		#else
		__checkForUpdates(allowRC, force, callback);
		#end
	}

	private static function getReleases(allowRC:Bool = false):Array<GitHubRelease> {
		var releases:Array<GitHubRelease> = [];
		try { releases = GitHub.getReleases(Flags.UPDATER_REPO_OWNER, Flags.UPDATER_REPO_NAME, (e) -> throw e); }
		catch (e) {
			Logs.error('Failed to get releases: ${e.details()}');
			return releases;
		}

		return GitHub.filterReleases(releases, allowRC);
	}

}

typedef UpdateCheckResult = {
	var success:Bool;
	var needsUpdate:Bool;
	var releases:Array<GitHubRelease>;
	var date:Date;
	var error:Null<String>;
	@:optional var versionTag:String;
}
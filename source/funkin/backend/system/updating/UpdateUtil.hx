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
	public static var disabled:Bool = false;

	#if (target.threaded)
	private static var mutex:Mutex;
	#end

	public static function init() {
		// deletes what the last update left behind
		#if sys
		var progPath = Sys.programPath();
		for (leftover in [Path.join([Path.directory(progPath), AsyncUpdater.BACKUP_FOLDER]), '${Path.withoutExtension(progPath)}.bak']) try {  // windows processes are slow to close, so in case
			if (!FileSystem.exists(leftover)) continue;
			if (FileSystem.isDirectory(leftover)) {
				CoolUtil.deleteFolder(leftover);
				FileSystem.deleteDirectory(leftover);
			} else FileSystem.deleteFile(leftover);
		} catch (e) Logs.warn('Could not delete $leftover: $e');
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
		if (disabled || !Options.allowUpdates) return false;
		return force || (Date.now().getTime() - lastUpdateCheck.date.getTime() > CHECK_UPDATES_EVERY);
	}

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
			// We also check if this build already knew the tag of that release: if it did, it is that release or a newer build.
			// fuck git ls-remote sorting tags by name bruh
			var knownTags:Array<String> = [for (data in GitCommitMacro.releaseTags) data.tag];
			lastUpdateCheck.needsUpdate = (
				knownTags.length > 0 && // no tags = compiled offline, so idk???
				latestRelease.target_commitish != GitCommitMacro.commitHashLong &&
				!knownTags.contains(latestRelease.tag_name)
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

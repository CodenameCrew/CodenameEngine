package funkin.backend.system.updating;

import funkin.backend.system.github.GitHub;
import funkin.backend.system.github.GitHubRelease;
import funkin.backend.system.macros.GitCommitMacro;
import funkin.backend.system.Logs;
import lime.app.Application;
import sys.FileSystem;
import haxe.io.Path;

#if (target.threaded)
#if ALLOW_MULTITHREADING
import funkin.backend.utils.ThreadUtil;
#end
import sys.thread.Thread;
import sys.thread.Mutex;
#end

class UpdateUtil {
	public static var CHECK_UPDATES_EVERY:Int = 60 * 60 * 1000; // 1 hour in milliseconds
	public static var disabled:Bool = false;

	public static var lastUpdateCheck:Null<UpdateCheckResult> = null;

	#if (target.threaded)
	private static var __waitCallbacks:Array<UpdateCheckResult->Void>;
	private static var __mutex:Mutex;
	private static var __lastUpdateTicks:Float;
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

		#if (target.threaded)
		__waitCallbacks = [];
		__mutex = new Mutex();

		#if UPDATE_CHECKING
		if (!UpdateUtil.disabled) #if ALLOW_MULTITHREADING ThreadUtil.execAsync #else Thread.create #end(__check.bind(Options.allowReleaseCandidates, true, false));
		#end
		#end
	}

	public static function check(?allowRC:Bool, force:Bool = false, ?callback:UpdateCheckResult -> Void, lazy:Bool = false):Void {
		if (allowRC == null) allowRC = Options.allowReleaseCandidates;

		#if (target.threaded)
		if (__mutex.tryAcquire()) {
			if (__shouldCheck(allowRC, lazy) || force) {
				__waitCallbacks.push(callback);
				#if ALLOW_MULTITHREADING ThreadUtil.execAsync #else Thread.create #end(__check.bind(cast allowRC, true, true));
				__mutex.release();
			}
			else {
				__mutex.release();
				callback(lastUpdateCheck);
			}
		}
		else
			__waitCallbacks.push(callback);
		#else
		callback(__check(cast allowRC, true, false));
		#end
	}

	public static function getReleases(?allowRC:Bool):Array<GitHubRelease> {
		var releases:Array<GitHubRelease> = [];
		try { releases = GitHub.getReleases(Flags.UPDATER_REPO_OWNER, Flags.UPDATER_REPO_NAME, (e) -> throw e); }
		catch (e) {
			Logs.error('Failed to get releases: ${e.details()}');
			return releases;
		}
		return GitHub.filterReleases(releases, allowRC ?? Options.allowReleaseCandidates);
	}

	@:dox(hide) private static function __check(allowRC:Bool, force:Bool, lazy:Bool):UpdateCheckResult {
		#if (target.threaded)
		var wasAcquired = !__mutex.tryAcquire();
		if (wasAcquired) __mutex.acquire();

		if ((!force || wasAcquired) && !__shouldCheck(allowRC, lazy)) {
			__mutex.release();
			return lastUpdateCheck;
		}

		__lastUpdateTicks = FlxG.game.ticks;
		FlxG.signals.preUpdate.add(__updateCheckUpdates);

		__checkForUpdates(allowRC);
		__mutex.release();

		return lastUpdateCheck;
		#else
		if (!__shouldCheck(allowRC, lazy)) return lastUpdateCheck;
		return __checkForUpdates(allowRC);
		#end
	}

	#if (target.threaded)
	@:dox(hide) private static function __updateCheckUpdates() {
		var acquired = __mutex.tryAcquire();
		if (acquired || (FlxG.game.ticks - __lastUpdateTicks) * 0.001 >= Flags.UPDATE_TIMEOUT) {
			for (callback in __waitCallbacks) callback(lastUpdateCheck);
			__waitCallbacks.resize(0);

			FlxG.signals.preUpdate.remove(__updateCheckUpdates);
			if (acquired) __mutex.release();
		}
	}
	#end

	@:dox(hide) private static function __checkForUpdates(allowRC:Bool):UpdateCheckResult {
		var updateCheck:UpdateCheckResult;

		try {
			var releases = GitHub.filterReleases(GitHub.getReleases(Flags.UPDATER_REPO_OWNER, Flags.UPDATER_REPO_NAME, (e) -> throw e),
				allowRC);

			var latestRelease = releases[0];

			// We also check if this build already knew the tag of that release: if it did, it is that release or a newer build.
			// fuck git ls-remote sorting tags by name bruh
			var knownTags:Array<String> = [for (data in GitCommitMacro.releaseTags) data.tag];

			updateCheck = {
				success: true,
				needsUpdate: latestRelease != null && (
					knownTags.length > 0 // no tags = compiled offline, so idk???
						&& latestRelease.target_commitish != GitCommitMacro.commitHashLong
						&& !knownTags.contains(latestRelease.tag_name)
					),
				releases: releases,
				date: Date.now(),
				versionTag: latestRelease.tag_name,
				error: null,
				rcAllowed: allowRC
			};

			lastUpdateCheck = updateCheck;
		}
		catch (e) {
			Logs.error('Failed to get releases: ${e.details()}');

			updateCheck = {
				success: false,
				needsUpdate: false,
				releases: [],
				date: Date.now(),
				error: e.toString(),
				rcAllowed: allowRC
			}

			if (lastUpdateCheck == null) lastUpdateCheck = updateCheck;
		}

		return updateCheck;
	}

	private static function __shouldCheck(allowRC:Bool, lazy:Bool):Bool {
		#if UPDATE_CHECKING
		if (disabled || !Options.allowUpdates) return false;
		return lastUpdateCheck == null
			|| allowRC != lastUpdateCheck.rcAllowed
			|| !lazy
			&& (!lastUpdateCheck.success || Date.now().getTime() - lastUpdateCheck.date.getTime() > CHECK_UPDATES_EVERY);
		#else
		return false;
		#end
	}
}

typedef UpdateCheckResult = {
	var success:Bool;
	var needsUpdate:Bool;
	var releases:Array<GitHubRelease>;
	var date:Date;
	var error:Null<String>;
	var rcAllowed:Bool;
	@:optional var versionTag:String;
}

package funkin.backend.system.updating;

import funkin.backend.system.github.GitHub;
import funkin.backend.system.github.GitHubRelease;
import funkin.backend.system.macros.GitCommitMacro;
import funkin.backend.system.Logs;
import sys.FileSystem;
import haxe.io.Path;

#if (target.threaded)
#if !ALLOW_MULTITHREADING
import sys.thread.Thread;
#end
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
		for (leftover in [Path.join([Path.directory(progPath), AsyncUpdater.BACKUP_FOLDER]), '${Path.withoutExtension(progPath)}.bak']) {
			if (!FileSystem.exists(leftover)) continue;
			if (FileSystem.isDirectory(leftover)) CoolUtil.deleteFolder(leftover, true);
			else try FileSystem.deleteFile(leftover)
			catch (e) Logs.warn('Could not delete $leftover: $e');
		}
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
		if (callback == null) callback = (_) -> {};

		if (disabled || (!force && !Options.allowUpdates)) return callback(__noUpdate(allowRC, disabled ? "The updater is disabled" : "Updates are turned off"));

		#if (target.threaded)
		if (__mutex.tryAcquire()) {
			if (__shouldCheck(allowRC, lazy) || force) {
				__waitCallbacks.push(callback);
				__mutex.release();
				#if ALLOW_MULTITHREADING ThreadUtil.execAsync #else Thread.create #end(__check.bind(cast allowRC, true, true));
			} else {
				__mutex.release();
				callback(lastUpdateCheck ?? __noUpdate(allowRC, "No update check has finished yet"));
			}
		} else {
			__waitCallbacks.push(callback);
			__lastUpdateTicks = FlxG.game.ticks;
			FlxG.signals.preUpdate.add(__updateCheckUpdates);
		}
		#else
		callback(__check(cast allowRC, true, false) ?? __noUpdate(allowRC, "No update check has finished yet"));
		#end
	}

	@:dox(hide) private static function __check(allowRC:Bool, force:Bool, lazy:Bool):UpdateCheckResult {
		#if (target.threaded)
		var wasAcquired = !__mutex.tryAcquire();
		if (wasAcquired) __mutex.acquire();

		__lastUpdateTicks = FlxG.game.ticks;
		FlxG.signals.preUpdate.add(__updateCheckUpdates);

		if ((!force || wasAcquired) && !__shouldCheck(allowRC, lazy)) {
			__mutex.release();
			return lastUpdateCheck;
		}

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
			var callbacks = __waitCallbacks.copy();
			__waitCallbacks.resize(0);
			for (callback in callbacks) callback(lastUpdateCheck ?? __noUpdate(Options.allowReleaseCandidates, "The update check timed out"));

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
				versionTag: (latestRelease == null) ? "???" : latestRelease.tag_name,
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

	@:dox(hide) private static function __noUpdate(allowRC:Bool, reason:String):UpdateCheckResult return {
		success: false,
		needsUpdate: false,
		releases: [],
		date: Date.now(),
		error: reason,
		rcAllowed: allowRC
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

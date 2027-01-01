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
	// THE THREAD IS ONLY RAN ONCE!! NEVER MORE!!
	// NO NEED TO PUT ANYMORE OF VARIABLES TO CHECK!!
	private static var __waitCallbacks:Array<UpdateCheckResult->Void>;
	private static var __mutex:Mutex;
	private static var __lastUpdateTicks:Float;
	#end

	public static function init() {
		// deletes what the last update left behind
		#if sys
		final progPath = Sys.programPath();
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
		if (!disabled) #if ALLOW_MULTITHREADING ThreadUtil.execAsync #else Thread.create #end(__check.bind(Options.allowReleaseCandidates));
		#end
		#end
	}

	public static function check(?allowRC:Bool, force:Bool = false, ?callback:UpdateCheckResult -> Void, lazy:Bool = false):Void {
		var _allowRC:Bool = cast (allowRC ?? Options.allowReleaseCandidates);

		if (disabled || #if UPDATE_CHECKING (!force && !Options.allowUpdates) #else !force #end) {
			if (callback != null) callback(__getFailedUpdateCheck(_allowRC, disabled ? "The updater is disabled for this session" : "Updates are turned off"));
			return;
		}

		#if (target.threaded)
		if (__mutex.tryAcquire()) {
			if (force || __shouldCheck(allowRC, lazy)) {
				if (callback != null) __pushCallback(cast callback);
				#if ALLOW_MULTITHREADING ThreadUtil.execAsync #else Thread.create #end(__check.bind(_allowRC));
				__mutex.release();
			}
			else if (callback != null) {
				__mutex.release();
				callback(lastUpdateCheck);
			}
		}
		else if (callback != null) __pushCallback(cast callback);
		#else
		if (force || __shouldCheck(_allowRC, lazy)) {
			var updateCheck = __getUpdateCheck(_allowRC);
			if (callback != null) callback(updateCheck);
		}
		#end
	}

	private static function __shouldCheck(allowRC:Bool, lazy:Bool):Bool {
		return lastUpdateCheck == null
			|| allowRC != lastUpdateCheck.rcAllowed
			|| !lazy
			&& (!lastUpdateCheck.success || Date.now().getTime() - lastUpdateCheck.date.getTime() > CHECK_UPDATES_EVERY);
	}

	#if (target.threaded)
	@:dox(hide) private static function __check(allowRC:Bool) {
		__mutex.acquire();
		__getUpdateCheck(allowRC);
		__mutex.release();
	}

	@:dox(hide) private static function __pushCallback(callback:UpdateCheckResult -> Void) {
		__waitCallbacks.push(callback);

		if (!FlxG.signals.preUpdate.has(__updateCheckUpdates)) {
			__lastUpdateTicks = FlxG.game.ticks;
			FlxG.signals.preUpdate.add(__updateCheckUpdates);
		}
	}

	@:dox(hide) private static function __updateCheckUpdates() {
		var acquired = __mutex.tryAcquire();
		if (acquired || (FlxG.game.ticks - __lastUpdateTicks) * 0.001 > Flags.UPDATE_TIMEOUT) {
			if (!acquired) __mutex.acquire();

			for (callback in __waitCallbacks) callback(lastUpdateCheck);
			__waitCallbacks.resize(0);

			FlxG.signals.preUpdate.remove(__updateCheckUpdates);
			if (acquired) __mutex.release();
		}
	}
	#end

	@:dox(hide) private static function __getUpdateCheck(allowRC:Bool) {
		var updateCheck:UpdateCheckResult;

		try {
			// reset cache check
			var releases = GitHub.filterReleases(GitHub.getReleases(Flags.UPDATER_REPO_OWNER, Flags.UPDATER_REPO_NAME, (e) -> throw e), allowRC);
			var latestRelease = releases[0];

			// We also check if this build already knew the tag of that release: if it did, it is that release or a newer build.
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
				versionTag: latestRelease?.tag_name ?? null,
				error: null,
				rcAllowed: allowRC
			};

			lastUpdateCheck = updateCheck;
		}
		catch (e) {
			Logs.error('Failed to get releases: ${e.details()}');

			updateCheck = __getFailedUpdateCheck(allowRC, e.toString());
			if (lastUpdateCheck == null) lastUpdateCheck = updateCheck;
		}

		updateCheck;
		return updateCheck;
	}

	@:dox(hide) private static inline function __getFailedUpdateCheck(allowRC:Bool, reason:String):UpdateCheckResult {
		return {
			success: false,
			needsUpdate: false,
			releases: [],
			date: Date.now(),
			error: reason,
			rcAllowed: allowRC
		};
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

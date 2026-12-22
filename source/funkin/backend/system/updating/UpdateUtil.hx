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

using funkin.backend.system.github.GitHub;

class UpdateUtil {
	public static var CHECK_UPDATES_EVERY:Int = (60 * 60 * 1000); // 1 hour in milliseconds

	public static var lastUpdateCheck:Null<UpdateCheckResult>;

	#if (target.threaded)
	private static var __waitCallbacks:Array<UpdateCheckResult->Void>;
	private static var __mutex:Mutex;
	#end

	public static function init() {
		// deletes old bak file if it exists
		#if sys
		var bakPath = '${Path.withoutExtension(Sys.programPath())}.bak';
		if (FileSystem.exists(bakPath)) FileSystem.deleteFile(bakPath);
		#end

		#if (target.threaded)
		__waitCallbacks = [];
		__mutex = new Mutex();

		#if UPDATE_CHECKING
		#if ALLOW_MULTITHREADING ThreadUtil.execAsync #else Thread.create #end(__check.bind(true, false));
		#end
		#end
	}

	public static function check(force = false, callback:UpdateCheckResult->Void, lazy = false) {
		#if (target.threaded)
		if (__mutex.tryAcquire()) {
			if (__shouldCheck(lazy) || force) {
				__waitCallbacks.push(callback);
				__mutex.release();
				#if ALLOW_MULTITHREADING ThreadUtil.execAsync #else Thread.create #end(__check.bind(force, false));
			}
			else {
				__mutex.release();
				callback(lastUpdateCheck);
			}
		}
		else
			__waitCallbacks.push(callback);
		#else
		callback(__check(true, false));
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

	@:dox(hide) private static function __check(force = false, lazy = false):UpdateCheckResult {
		#if (target.threaded)
		var wasAcquired = !__mutex.tryAcquire();
		if (wasAcquired) __mutex.acquire();

		if ((!force || wasAcquired) && !__shouldCheck(lazy)) {
			__mutex.release();
			return lastUpdateCheck;
		}

		lastUpdateCheck = __checkForUpdates();
		__mutex.release();

		FlxG.signals.preUpdate.addOnce(__callWaitCallbacks);

		return lastUpdateCheck;
		#else
		if (!__shouldCheck(lazy)) return lastUpdateCheck;
		return lastUpdateCheck = __checkForUpdates();
		#end
	}

	#if (target.threaded)
	@:dox(hide) private static function __callWaitCallbacks() {
		for (callback in __waitCallbacks) callback(lastUpdateCheck);
		__waitCallbacks.resize(0);
	}
	#end

	@:dox(hide) private static function __checkForUpdates():UpdateCheckResult {
		var updateCheck:UpdateCheckResult;

		try {
			var releases = GitHub.filterReleases(GitHub.getReleases(Flags.UPDATER_REPO_OWNER, Flags.UPDATER_REPO_NAME, (e) -> throw e),
				Options.allowReleaseCandidates);

			var latestRelease = releases[0];

			updateCheck = {
				success: true,
				needsUpdate: latestRelease != null && (latestRelease.target_commitish != GitCommitMacro.commitHashLong || latestRelease.tag_name != Flags.UPDATER_VERSION_TAG),
				releases: releases,
				date: Date.now(),
				versionTag: latestRelease.tag_name,
				error: null,
				rcAllowed: Options.allowReleaseCandidates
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
				rcAllowed: Options.allowReleaseCandidates
			}

			if (lastUpdateCheck == null) lastUpdateCheck = updateCheck;
		}

		return updateCheck;
	}

	private static function __shouldCheck(lazy:Bool):Bool {
		#if UPDATE_CHECKING
		if (!Options.allowUpdates) return false;
		return lastUpdateCheck == null || (Options.allowReleaseCandidates != lastUpdateCheck.rcAllowed) || !lazy && Date.now().getTime() - lastUpdateCheck.date.getTime() > CHECK_UPDATES_EVERY;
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
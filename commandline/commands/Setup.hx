package commands;

import haxe.crypto.Sha256;
import haxe.xml.Access;
import haxe.Json;
import sys.io.File;
import sys.io.Process;
import sys.FileSystem;

class Setup {
	private static function recursiveDelete(path:String) {
		for(file in FileSystem.readDirectory(path)) {
			var p = '$path/$file';
			if(FileSystem.isDirectory(p))
				recursiveDelete(p);
			else
				FileSystem.deleteFile(p);
		}
		FileSystem.deleteDirectory(path);
	}

	public static function addMissingFolders(path:String):String {
		#if sys
		var folders:Array<String> = path.split("/");
		var currentPath:String = "";

		for (folder in folders) {
			currentPath += folder + "/";
			if (!FileSystem.exists(currentPath))
				FileSystem.createDirectory(currentPath);
		}
		#end
		return path;
	}

	public static function main(args:Array<String>) {
		var args = ArgParser.parse(args, [
			"s" => "silent-progress",
			"S" => "silent-progress",
			"all" => "reinstall",
			"silent" => "silent-progress",
			"f" => "fast",
			"F" => "fast",
			"i" => "ignore-sum"
		]);
		var CHECK_VSTUDIO = !args.existsOption("no-vscheck");
		var CHECK_GIT = !args.existsOption("no-gitcheck");
		var REINSTALL_ALL = args.existsOption("reinstall");
		var IGNORE_SUM = REINSTALL_ALL || args.existsOption("ignore-sum");
		var SILENT = args.existsOption("silent-progress");
		var FAST = args.existsOption("fast");
		// TODO: add only install missing libs

		var libFile = "./building/libs.xml";
		if(args.existsOption("lib")) {
			libFile = args.getOption("lib");
			if(libFile == null) {
				Sys.println('Please specify a file with the --lib option as --lib=path/to/libs.xml');
				return;
			}
		}
		if(!FileSystem.exists(libFile)) {
			Sys.println('File $libFile does not exist.');
			return;
		}

		var libFileContents = File.getContent(libFile);
		var libSum = Sha256.encode(libFileContents);

		var libSumFile = libFile + ".sum";
		var libSumToCompare = "";
		try {
			var libSumFileContents = File.getContent(libSumFile);
			if (!IGNORE_SUM && libSum == libSumFileContents) {
				prettyPrint([
					"libs.xml has remained unchanged since the last time the setup subcommand was run.",
					"If you want to force a reinstall of the currently installed libraries, then please pass the --ignore-sum flag,",
					'or delete the generated $libSumFile file.',
				].join("\n"));
				return;
			}
		} catch (_) {}

		function command(cmd:String) {
			Sys.println(cmd); // TODO: ansi color
			Sys.command(cmd);
		}

		if (CHECK_VSTUDIO && Compiler.getBuildTarget().toLowerCase() == "windows" && !vswhere([  // moved this above everything due to rebuild commands  - Nex
			"-latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64",
			"-products * -requiresAny -requires Microsoft.VisualStudio.Component.Windows10SDK.19041 Microsoft.VisualStudio.Component.Windows11SDK.*"
		])) {
			prettyPrint("Installing Microsoft Visual Studio Community Components (Dependency)");

			// thanks to @crowplexus for these two lines!  - Nex
			command("curl -L -# -o vs_Community.exe https://aka.ms/vs/17/release/vs_community.exe");
			command("vs_Community.exe --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.Windows10SDK.19041 -p");  // i know some other versions may work too, but just in case  - Nex
			FileSystem.deleteFile("vs_Community.exe");

			prettyPrint("Because of this component, if you want to compile, you need to restart the device.\nAFTER YOU REBOOT, remember to run this setup again to install the remaining engine's libraries!");
			Sys.print("Do you wish to do it now [y/n]? ");
			if (Sys.stdin().readLine().toLowerCase() == "y") command("shutdown /r /t 0 /f");
			return;
		}

		var hasHaxelib = false;
		try {
			final process = new Process('haxelib version');
			hasHaxelib = process.exitCode(true) == 0;
			process.close();
		} catch (_) {}
		if (!hasHaxelib) {  // yes, it can happen in rare occasions sob  - Nex
			prettyPrint([
				"!! ERROR !!",
				"Haxelib is required to install the engine's libraries but it was not found on your system.",
				"Please install Haxelib (https://lib.haxe.org/p/haxelib/) and run this setup again!",
				"NOTE: Downloading it as a library is not enough, you MUST install it and add it to your PATH (check online if you don't know how to, its pretty easy)!"
			].join("\n"));
			return;
		}

		var commandSuffix = " --always";
		if (SILENT) commandSuffix += " --quiet";

		prettyPrint("Globally updating Haxelib");  // some people having issues with older haxelibs when trying to pull some submodules brah  - Nex
		command('haxelib$commandSuffix --global update haxelib');

		final events:Array<Event> = [];
		final libsXML:Access = new Access(Xml.parse(libFileContents).firstElement());

		function handleLib(libNode:Access) {
			switch(libNode.name) {
				case "lib" | "git" | "custom":
					final lib:Library = {
						name: libNode.att.name,
						type: libNode.name,
						skipDeps: libNode.has.skipDeps ? libNode.att.skipDeps == "true" : false,
					};
					if (libNode.has.global) lib.global = libNode.att.global;
					switch (lib.type) {
						case "lib":
							if (libNode.has.version) lib.version = libNode.att.version;
						case "git":
							if (libNode.has.url) lib.url = libNode.att.url;
							if (libNode.has.ref) lib.ref = libNode.att.ref;
					}
					events.push({
						type: INSTALL,
						data: lib
					});
				case "cmd":
					events.push({
						type: CMD,
						data: {
							inLib: libNode.has.inLib ? libNode.att.inLib : null,
							dir: libNode.has.dir ? libNode.att.dir : null,
							lines: {
								if(Lambda.count(libNode.nodes.line) > 0)
								[
									for(line in libNode.nodes.line)
										line.innerData
								];
								else
								[
									libNode.has.cmd ? libNode.att.cmd : "echo 'No command specified'"
								];
							}
						}
					});
				case "print":
					events.push({
						type: PRINT,
						data: {
							text: libNode.innerData,
							pretty: libNode.has.pretty && libNode.att.pretty == "true"
						}
					});
				default:
					Sys.println('Unknown library type ${libNode.name}');
			}
		}

		final platform = switch(Sys.systemName()) {
			case "Windows": "windows";
			case "Mac": "mac";
			case "Linux": "linux";
			case def: def.toLowerCase();
		}

		final defines = args.args.copy();
		defines.push(platform);
		defines.push("true");
		if (args.args.length == 0) defines.push("all");
		if (args.existsOption("no-lime-rebuild")) defines.push("no-lime-rebuild");

		function parse(libNode:Access) {
			if (libNode.name == "if" || libNode.name == "unless") {
				var cond = libNode.att.cond;
				if (Utils.evaluateArgsCondition(cond, defines) != (libNode.name == "if")) return;

				for (child in libNode.elements) parse(child);
			} else handleLib(libNode);
		}
		for (libNode in libsXML.elements) parse(libNode);

		var hasGit = false;
		try {
			final process = new Process('git --version');
			hasGit = process.exitCode(true) == 0;
			process.close();
		} catch (_) {}
		if (CHECK_GIT && Lambda.exists(events, e -> e.type == INSTALL && (e.data:Library).type == "git") && !hasGit) {
			prettyPrint([
				"!! ERROR !!",
				"Git is required to install the engine's libraries but it was not found on your system.",
				"Please install Git (https://git-scm.com/downloads) and run this setup again!"
			].join("\n"));
			return;
		}

		// to prevent messing with currently installed libs
		if (REINSTALL_ALL && FileSystem.exists('.haxelib'))
			recursiveDelete('.haxelib');

		if (!FileSystem.exists('.haxelib') && Sys.command('haxelib newrepo') != 0)  // in case the command doesnt go well as a fallback, idk  - Nex
			FileSystem.createDirectory('.haxelib');

		for (event in events) {
			switch(event.type) {
				case INSTALL:
					var lib:Library = event.data;
					var globalSuffix:Null<String> = lib.global == "true" ? " --global" : "";
					var skipDeps = lib.skipDeps ? " --skip-dependencies" : "";
					var commandPrefix = commandSuffix + globalSuffix + skipDeps;// + " --no-timeout";
					switch(lib.type) {
						case "lib":
							prettyPrint((lib.global == "true" ? "Globally installing" : "Locally installing") + ' "${lib.name}"...');
							command('haxelib$commandPrefix install ${lib.name} ${lib.version != null ? " " + lib.version : " "}');
						case "git":
							prettyPrint((lib.global == "true" ? "Globally installing" : "Locally installing") + ' "${lib.name}" from git url "${lib.url}"');
							if(FAST) {
								var oldcwd = Sys.getCwd();
								var newCwd = oldcwd + "/.haxelib/" + lib.name + "/";
								var newCwdGit = newCwd + "git/";
								addMissingFolders(newCwdGit);
								Sys.setCwd(newCwd);
								File.saveContent(".current", "git");
								if(FileSystem.exists(newCwdGit)) recursiveDelete(newCwdGit);
								command('git clone ${lib.url} ${lib.name} --depth 1${lib.ref != null ? " --branch " + lib.ref : ""} --progress');
								FileSystem.rename(newCwd + lib.name, newCwdGit);
								Sys.setCwd(oldcwd);
							} else {
								command('haxelib$commandPrefix git ${lib.name} ${lib.url}${lib.ref != null ? ' ${lib.ref}' : ''}');
							}
						case "custom":
							command('haxelib$commandPrefix dev ${lib.name} "./libraries/${lib.name}"');
						default:
							prettyPrint('Cannot resolve library of type "${lib.type}"');
					}
				case CMD:
					var cmd:CmdData = event.data;
					var lib = cmd.inLib;
					var dir = "";
					if(cmd.dir != null) {
						dir = "/" + cmd.dir;
					}
					var oldCwd = Sys.getCwd();
					if(lib != null) {
						final libPrefix = '.haxelib/$lib';
						if(FileSystem.exists(libPrefix)) {
							if(FileSystem.exists(libPrefix + '/.dev')) { // haxelib dev
								final devPath = File.getContent(libPrefix + '/.dev');
								if(!FileSystem.exists(devPath)) {
									Sys.println('Cannot find dev path $devPath for $lib');
									Sys.setCwd(oldCwd);
									continue;
								}
								Sys.setCwd(devPath + dir);
							} else if(FileSystem.exists(libPrefix + '/.current')) {
								final rawVersion = StringTools.trim(File.getContent(libPrefix + '/.current'));
								final version = FileSystem.exists(libPrefix + '/$rawVersion') ? rawVersion : StringTools.replace(rawVersion, ".", ",");
								if(!FileSystem.exists(libPrefix + '/$version')) {
									Sys.println('Cannot find version $rawVersion of $lib');
									Sys.setCwd(oldCwd);
									continue;
								}
								Sys.setCwd(libPrefix + '/$version' + dir);
							} else {
								Sys.println('Cannot find .dev or .current file in $libPrefix');
								Sys.setCwd(oldCwd);
								continue;
							}
						}
					}
					for(line in cmd.lines) {
						final line = StringTools.replace(line, "$PLATFORM", platform);
						//Sys.println(line);
						command(line);
					}
					Sys.setCwd(oldCwd);
				case PRINT:
					final data:PrintData = event.data;
					if(data.pretty)
						prettyPrint(data.text);
					else
						Sys.println(data.text);
			}
		}

		if (!libsXML.has.checkVersion || Utils.evaluateArgsCondition(libsXML.att.checkVersion, defines)) {
			final process = new Process('haxe --version');
			final haxeVer = process.stdout.readLine();
			process.exitCode(true);
			process.close();

			// check for outdated haxe
			final curHaxeVer = [for(v in haxeVer.split(".")) Std.parseInt(v)];
			final minumumVersion = [4, 3, 7];
			for(i in 0...minumumVersion.length) {
				if (curHaxeVer[i] > minumumVersion[i]) break;
				if (curHaxeVer[i] < minumumVersion[i]) {
					prettyPrint([
						"!! WARNING !!",
						"Your current Haxe version is outdated.",
						'You\'re using ${haxeVer}, whilst the required version is 4.3.7 or newer.',
						'The engine may not compile with your current version of Haxe.',
						'We recommend upgrading to 4.3.7 or newer'
					].join("\n"));
					break;
				}
			}
		}

		try File.saveContent(libSumFile, libSum) catch (_) {}
	}

	public static function vswhere(args:Array<String>) {
		var files = Sys.getEnv("ProgramFiles(x86)");
		if (files == null) files = "C:/Program Files (x86)";

		// vswhere.exe is used to find any visual studio related installations on the system, including full visual studio ide installations, visual studio build tools installations, and other related components  - Nex
		final vswhere = '$files/Microsoft Visual Studio/Installer/vswhere.exe';
		if (!FileSystem.exists(vswhere)) return false;

		for (arg in args) {
			final process = new Process(vswhere, arg.split(" "));
			final bytes = process.stdout.readAll();
			final exitCode = process.exitCode(true);
			process.close();

			var hasOutput = false;
			for (i in 0...bytes.length) {  // apparently .toString() can crash with some special characters, while adding -utf8 could fix the issue i feel like this is more global also for older vswhere versions  - Nex
				final b = bytes.get(i);
				if (b != 32 && !(b > 8 && b < 14)) {
					hasOutput = true;
					break;
				}
			}

			if (exitCode != 0 || !hasOutput) return false;  // vswhere returns an error code only when theres an actual process error, not if it cant find the component; if it cant find it returns an empty string  - Nex
		}

		return true;
	}

	public static function prettyPrint(text:String) {
		final lines = text.split("\n");
		var length = -1;
		for(line in lines)
			if(line.length > length)
				length = line.length;
		var header = "══════";
		for(i in 0...length)
			header += "═";
		Sys.println("");
		Sys.println('╔$header╗');
		for(line in lines) {
			Sys.println('║   ${centerText(line, length)}   ║');
		}
		Sys.println('╚$header╝');
	}


	public static function centerText(text:String, width:Int):String {
		final centerOffset = (width - text.length) / 2;
		final left = repeat(' ', Math.floor(centerOffset));
		final right = repeat(' ', Math.ceil(centerOffset));
		return left + text + right;
	}

	public static inline function repeat(ch:String, amt:Int) {
		var str = "";
		for(i in 0...amt)
			str += ch;
		return str;
	}
}

typedef Library = {
	var name:String;
	var type:String;
	var skipDeps:Bool;
	var ?global:String;
	var ?recursive:String;
	var ?version:String;
	var ?ref:String;
	var ?url:String;
}

typedef Event = {
	var type:EventType;
	var data:Dynamic;
}

typedef CmdData = {
	var inLib:String;
	var dir:String;
	var lines:Array<String>;
}

typedef PrintData = {
	var text:String;
	var ?pretty:Bool;
}

enum abstract EventType(Int) {
	var INSTALL = 0;
	var CMD = 1;
	var PRINT = 2;
}
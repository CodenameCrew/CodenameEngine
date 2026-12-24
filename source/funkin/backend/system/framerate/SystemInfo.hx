package funkin.backend.system.framerate;

import funkin.backend.system.Logs;
#if (windows || mac)
import funkin.backend.utils.native.HiddenProcess;
#end
#if cpp
import cpp.Float64;
import cpp.UInt64;
#end
#if windows
import funkin.backend.utils.native.Windows;
#end
#if linux
import sys.io.File;
#end

using StringTools;
import funkin.backend.system.macros.StringMacro;

class SystemInfo extends FramerateCategory {
	public static var osInfo:String = "Unknown";
	public static var gpuName:String = "Unknown";
	public static var vRAM:String = "Unknown";
	public static var cpuName:String = "Unknown";
	public static var totalMem:String = "Unknown";
	public static var memType:String = "Unknown";
	public static var gpuMaxSize:String = "Unknown";

	static var __formattedSysText:String = "";

	public static function init() {
		#if linux
		var osRelease = null;
		try {
			var input = File.read("/etc/os-release", false);
			osRelease = input.readAll().toString();
			input.close();
		} catch (_) {}

		if (osRelease == null) Logs.error('Unable to grab OS Label');
		else {
			var osName = "";
			var osVersion = "";
			for (line in osRelease.split("\n")) {
				if (line.startsWith("PRETTY_NAME=")) {
					var index = line.indexOf('"');
					if (index != -1)
						osName = line.substring(index + 1, line.lastIndexOf('"'));
					else {
						var arr = line.split("=");
						arr.shift();
						osName = arr.join("=");
					}
				}
				if (line.startsWith("VERSION=")) {
					var index = line.indexOf('"');
					if (index != -1)
						osVersion = line.substring(index + 1, line.lastIndexOf('"'));
					else {
						var arr = line.split("=");
						arr.shift();
						osVersion = arr.join("=");
					}
				}
			}
			if (osName != "")
				osInfo = '${osName} ${osVersion}'.trim();
		}
		#else
		#if windows
		final buildNumber = Windows.getBuildNumber();

		if (buildNumber >= 9200) {
			final windowsCurrentVersionPath = "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion";
			var edition = RegistryUtil.get(HKEY_LOCAL_MACHINE, windowsCurrentVersionPath, "ProductName");

			var lcuKey = "WinREVersion"; // Last Cumulative Update Key On Older Windows Versions
			if (buildNumber >= 22000) {
				edition = edition.replace("Windows 10", "Windows 11");
				lcuKey = "LCUVer";
			}

			final lcuVersion = RegistryUtil.get(HKEY_LOCAL_MACHINE, windowsCurrentVersionPath, lcuKey);

			osInfo = edition;
			if (lcuVersion != null && lcuVersion != "")
				osInfo += ' ${lcuVersion}';
			else if (lime.system.System.platformVersion != null && lime.system.System.platformVersion != "")
				osInfo += ' ${lime.system.System.platformVersion}';
		}
		else
		#end
		if (lime.system.System.platformLabel != null && lime.system.System.platformLabel != "" && lime.system.System.platformVersion != null && lime.system.System.platformVersion != "")
			osInfo = '${lime.system.System.platformLabel.replace(lime.system.System.platformVersion, "").trim()} ${lime.system.System.platformVersion}';
		else
			Logs.error('Unable to grab OS Label');
		#end

		try {
			#if windows
			if (buildNumber >= 9200) {
				cpuName = RegistryUtil.get(HKEY_LOCAL_MACHINE, "HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0", "ProcessorNameString");
			}
			else {
				var process = new HiddenProcess("wmic", ["cpu", "get", "name"]);
				if (process.exitCode() != 0) throw 'Could not fetch CPU information';

				cpuName = process.stdout.readAll().toString().trim().split("\n")[1].trim();
			}
			#elseif mac
			var process = new HiddenProcess("sysctl -a | grep brand_string"); // Somehow this isn't able to use the args but it still works
			if (process.exitCode() != 0) throw 'Could not fetch CPU information';

			cpuName = process.stdout.readAll().toString().trim().split(":")[1].trim();
			#elseif linux
			var cpuInfo = null;
			var input = File.read("/proc/cpuinfo", false);
			cpuInfo = input.readAll().toString();
			input.close();
			if (cpuInfo == null) throw 'Could not fetch CPU information';

			for (line in cpuInfo.split("\n")) {
				if (line.indexOf("model name") == 0) {
					cpuName = line.substring(line.indexOf(":") + 2);
					break;
				}
			}
			#end
		} catch (e) {
			Logs.error('Unable to grab CPU Name: $e');
		}

		@:privateAccess if(FlxG.renderTile) { // Blit doesn't enable the gpu. Idk if we should fix this
			if (flixel.FlxG.stage.context3D != null && flixel.FlxG.stage.context3D.gl != null) {
				gpuName = Std.string(flixel.FlxG.stage.context3D.gl.getParameter(flixel.FlxG.stage.context3D.gl.RENDERER)).split("/")[0].trim();
				#if !flash
				var size = FlxG.bitmap.maxTextureSize;
				gpuMaxSize = size+"x"+size;
				#end
				var lower = gpuName.toLowerCase();
				if (lower.contains("llvmpipe") || lower.contains("softpipe") || lower.contains("swrast")) vRAM = "Software (RAM)";  // software renderers (cpu + system ram), mainly vms/containers with mesa  - Nex
				else if (openfl.display3D.Context3D.__glMemoryTotalAvailable != -1) {
					var vRAMBytes:Int = cast flixel.FlxG.stage.context3D.gl.getParameter(openfl.display3D.Context3D.__glMemoryTotalAvailable);
					if (vRAMBytes == 1000 || vRAMBytes == 1 || vRAMBytes <= 0) Logs.trace('Unable to grab GPU VRAM', ERROR, RED);
					else vRAM = getSizeString(vRAMBytes / 1024);
				}
			} else
				Logs.error('Unable to grab GPU Info');
		}

		#if cpp
		totalMem = Std.string(MemoryUtil.getTotalMem() / 1024) + " GB";
		#else
		Logs.error('Unable to grab RAM Amount');
		#end

		try {
			memType = MemoryUtil.getMemType();
		} catch (e) {
			Logs.error('Unable to grab RAM Type: $e');
		}
		formatSysInfo();
	}

	static function formatSysInfo() {
		var buf = new StringBuf();
		if (osInfo != "Unknown") {
			StringMacro.addLine(buf, 'System: ${osInfo}');
		}
		if (cpuName != "Unknown") {
			StringMacro.addLine(buf, '\nCPU: ${cpuName} ${openfl.system.Capabilities.cpuArchitecture} ${openfl.system.Capabilities.supports64BitProcesses ? "64-Bit" : "32-Bit"}');
		}
		if (gpuName != cpuName || vRAM != "Unknown") {
			var gpuNameKnown = gpuName != "Unknown" && gpuName != cpuName;
			var vramKnown = vRAM != "Unknown";

			if(gpuNameKnown || vramKnown) buf.add("\n");

			if(gpuNameKnown) {
				StringMacro.addLine(buf, 'GPU: ${gpuName}');
			}
			if(gpuNameKnown && vramKnown) buf.add(" | ");
			if(vramKnown) {
				StringMacro.addLine(buf, 'VRAM: ${vRAM}');
			}
		}
		//if (gpuMaxSize != "Unknown") StringMacro.addLine(buf, '\nMax Bitmap Size: ',gpuMaxSize);
		if (totalMem != "Unknown" && memType != "Unknown") {
			StringMacro.addLine(buf, '\nTotal MEM: ${totalMem} ${memType}');
		}
		__formattedSysText = buf.toString();
	}

	static function getSizeString(size:Float):String {
		if (size < 1024)
			return Std.int(size) + " MB";
		else if (size < 1024 * 1024)
			return Std.int(size / 1024) + " GB";
		else {
			var tb = size / (1024 * 1024);
			return Std.int(tb) + "." + CoolUtil.addZeros(Std.string(Std.int((tb % 1) * 100)), 2) + " TB";
		}
	}

	public function new() {
		super("System Info");
		visible = Options.fpsCounterSystem;
	}

	public override function __enterFrame(t:Float) {
		if (alpha <= 0.05 || !visible) return;

		var buf = new StringBuf();
		buf.add(__formattedSysText);
		if (__formattedSysText != '') buf.add('\n');
		StringMacro.addLine(buf, 'Garbage Collector: ${MemoryUtil.disableCount > 0 ? "OFF" : "ON"} (${MemoryUtil.disableCount})');
		_text = buf.toString();

		this.text.text = _text;
		super.__enterFrame(t);
	}
}

package funkin.backend.scripting;

import hscript.*;
import hscript.Expr.Error;
import hscript.Parser;
import hscript.utils.UnsafeReflect;
import openfl.Assets;
#if (cpp && scriptable)
import funkin.backend.scripting.cppia.CppiaModule;
#end

class HScript extends Script {
	public var interp:Interp;
	public var parser:Parser;
	public var expr:Expr;
	public var code:String = null;
	//public var folderlessPath:String;
	var __importedPaths:Map<String, Bool>;

	public static function initParser() {
		var parser = new Parser();
		parser.allowJSON = parser.allowMetadata = parser.allowTypes = true;
		parser.preprocessorValues = Script.getDefaultPreprocessors();
		return parser;
	}

	/** Pool of idle parsers, reused across script instances to avoid repeated Parser construction. **/
	private static var __parserPool:Array<Parser> = [];

	private static function getParser():Parser {
		var parser = __parserPool.pop();
		if (parser == null)
			return initParser();
		parser.line = 1; // reusing a parser only requires resetting `line`; all other vars get reset on parse
		return parser;
	}

	private static function returnParser(parser:Parser) {
		if (parser != null)
			__parserPool.push(parser);
	}

	public override function onCreate(path:String) {
		super.onCreate(path);

		interp = new Interp();

		try {
			if(Assets.exists(rawPath)) code = Assets.getText(rawPath);
		} catch(e) Logs.error('Error while reading $path: ${Std.string(e)}');

		parser = getParser();
		//folderlessPath = Path.directory(path);
		__importedPaths = [path => true];

		interp.errorHandler = _errorHandler;
		interp.warnHandler = _warnHandler;
		interp.importFailedCallback = importFailedCallback;
		interp.staticVariables = Script.staticVariables;
		interp.allowStaticVariables = interp.allowPublicVariables = true;

		interp.variables.set("trace", Reflect.makeVarArgs((args) -> {
			var v:String = Std.string(args.shift());
			for (a in args) v += ", " + Std.string(a);
			this.trace(v);
		}));

		#if GLOBAL_SCRIPT
		funkin.backend.scripting.GlobalScript.call("onScriptCreated", [this, "hscript"]);
		#end
		loadFromString(code);
	}

	public override function loadFromString(code:String) {
		try {
			if (code != null && code.length > 0)
				expr = parser.parseString(code, fileName);
		} catch(e:Error) {
			_errorHandler(e);
		} catch(e) {
			_errorHandler(new Error(ECustom(e.toString()), 0, 0, fileName, 0));
		}

		return this;
	}

	//region custom class import
	private function importFailedCallback(cl:Array<String>, ?asName:String, ?isWildcard:Bool):Bool {
		if(_importFailedCallback(cl, "source/", isWildcard) || _importFailedCallback(cl, "", isWildcard)) {
			return true;
		}
		return false;
	}

	private function _runScriptAsset(p:String, origin:String):Bool {
		if (__importedPaths.exists(p))
			return true; // no need to reimport again
		if (Assets.exists(p)) {
			var code = Assets.getText(p);
			var expr:Expr = null;
			try {
				if (code != null && code.length > 0) {
					parser.line = 1; // fun fact: this is all you need to reuse a parser without issues. all the other vars get reset on parse.
					expr = parser.parseString(code, origin);
				}
			} catch(e:Error) {
				_errorHandler(e);
			} catch(e) {
				_errorHandler(new Error(ECustom(e.toString()), 0, 0, fileName, 0));
			}
			if (expr != null) {
				@:privateAccess
				interp.exprReturn(expr);
				__importedPaths.set(p, true);
			}
			return true;
		}

		#if (cpp && scriptable)
		// path: mods/<mod>/source/Class.cppia
		// scripts: import Class;
		var p = '$assetsPath.cppia';
		if (__importedPaths.exists(p))
			return true;
		if (Assets.exists(p)) {
			var cls = CppiaModule.resolve(p, cl.join("."));
			if (cls == null && cl.length > 1)
				cls = CppiaModule.resolve(p, cl[cl.length - 1]);

			if (cls != null) {
				var varName = cl[cl.length - 1];
				if (cl.length > 1)
					interp.variables.set(cl.join("."), cls);
				if (varName != cl.join("."))
					interp.variables.set(varName, cls);
				__importedPaths.set(p, true);
				return true;
			}
			return false;
		}
		#end

		return false;
	}

	static final hxExts = ["hx", "hscript", "hsc", "hxs"];

	private function _importFailedCallback(cl:Array<String>, prefix:String, ?isWildcard:Bool):Bool {
		if(isWildcard) return _importWildcard(cl, prefix);

		var assetsPath = 'assets/$prefix${cl.join("/")}';
		for (hxExt in hxExts) {
			final p = '$assetsPath.$hxExt';
			final origin = cl.join('/') + '.' + hxExt;
			if (_runScriptAsset(p, origin)) return true;
		}
		return false;
	}

	//region custom class import wildcard
	private function _importWildcard(cl:Array<String>, prefix:String):Bool {
		final p = cl.copy();
		if (p.length > 0 && p[p.length - 1] == "*") p.pop();

		final relativeDir = p.join("/");
		return _loadWildcardDirScripts(prefix + relativeDir, relativeDir);
	}

	// the uh `/`
	private static inline function formatDirectory(path:String):String {
		return (path.length > 0 && !path.endsWith("/")) ? '$path/' : path;
	}

	// TODO: optimize this since it's running the folder scan twice - Jamextreme140
	private function _loadWildcardDirScripts(dir:String, relDir:String):Bool {
		var finished = false;

		// load files
		for(f in Paths.getFolderContent(dir, false)) {
			for (i in hxExts)
				if (f.endsWith('.$i')) {
					final path = 'assets/${formatDirectory(dir)}$f';
					final origin = (relDir.length > 0 ? '$relDir/' : '') + f;

					if (_runScriptAsset(path, origin)) finished = true;
					break;
				}
		}

		// recurse directories
		for(direct in Paths.getFolderDirectories(dir, false)) {
			final nextDir = formatDirectory(dir) + direct;
			final nextRelDir = formatDirectory(relDir) + direct;

			if(_loadWildcardDirScripts(nextDir, nextRelDir)) finished = true;
		}

		return finished;
	}
	//endregion
	//endregion

	private function _errorHandler(error:Error) {
		var fileName = error.origin;
		var oldfn = '$fileName:${error.line}: ';
		if(remappedNames.exists(fileName))
			fileName = remappedNames.get(fileName);
		var fn = '$fileName:${error.line}: ';
		var err = error.toString();
		while(err.startsWith(oldfn) || err.startsWith(fn)) {
			if (err.startsWith(oldfn)) err = err.substr(oldfn.length);
			if (err.startsWith(fn)) err = err.substr(fn.length);
		}

		Logs.traceColored([
			Logs.logText(fn, GREEN),
			Logs.logText(err, RED)
		], ERROR);
	}

	private function _warnHandler(error:Error) {
		var fileName = error.origin;
		var oldfn = '$fileName:${error.line}: ';
		if(remappedNames.exists(fileName))
			fileName = remappedNames.get(fileName);
		var fn = '$fileName:${error.line}: ';
		var err = error.toString();
		while(err.startsWith(oldfn) || err.startsWith(fn)) {
			if (err.startsWith(oldfn)) err = err.substr(oldfn.length);
			if (err.startsWith(fn)) err = err.substr(fn.length);
		}

		Logs.traceColored([
			Logs.logText(fn, GREEN),
			Logs.logText(err, YELLOW)
		], WARNING);
	}

	public override function setParent(parent:Dynamic) {
		interp.scriptObject = parent;
	}

	public override function onLoad() {
		@:privateAccess
		interp.execute(parser.mk(EBlock([]), 0, 0));
		if (expr != null) {
			interp.execute(expr);
			#if GLOBAL_SCRIPT
			funkin.backend.scripting.GlobalScript.call("onScriptSetup", [this, "hscript"]);
			#end
			call("new", []);
		}
	}

	public override function reload() {
		// save variables

		interp.allowStaticVariables = interp.allowPublicVariables = false;
		var savedVariables:Map<String, Dynamic> = [];
		var defaultVars = Script.getDefaultVariables(this);
		for(k=>e in interp.variables) {
			if (!Reflect.isFunction(e) && !defaultVars.exists(k)) {
				savedVariables[k] = e;
			}
		}
		var oldParent = interp.scriptObject;
		returnParser(parser);
		onCreate(path);

		for(k=>e in defaultVars)
			set(k, e);

		load();
		setParent(oldParent);

		for(k=>e in savedVariables)
			interp.variables.set(k, e);

		interp.allowStaticVariables = interp.allowPublicVariables = true;
	}

	private override function onCall(funcName:String, parameters:Array<Dynamic>):Dynamic {
		if (interp == null) return null;

		var func = interp.variables.get(funcName);
		if (func != null && Reflect.isFunction(func))
			return UnsafeReflect.callMethodSafe(null, func, parameters == null ? Script._EMPTY_ARGS : parameters);

		return null;
	}

	public override function get(val:String):Dynamic {
		return interp.variables.get(val);
	}

	public override function set(val:String, value:Dynamic) {
		interp.variables.set(val, value);
		// A runtime-injected variable may shadow a previously-cached VNotFound/type-resolve result, so drop stale cache entries.
		interp.invalidateCache();
	}

	public override function trace(v:Dynamic) {
		var posInfo = interp.posInfos();
		Logs.traceColored([
			Logs.logText('${fileName}:${posInfo.lineNumber}: ', GREEN),
			Logs.logText(Std.isOfType(v, String) ? v : Std.string(v))
		], TRACE);
	}

	public override function setPublicMap(map:Map<String, Dynamic>) {
		this.interp.publicVariables = map;
	}

	override public function destroy() {
		returnParser(parser);
		parser = null;
		interp = null; // TODO: make a proper interpreter cleanup
		super.destroy();
	}
}

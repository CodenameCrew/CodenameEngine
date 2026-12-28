package funkin.backend.utils;

import mini.Ini;
import mini.Section;
import mini.IniError;
import mini.types.ConfigFlags;

using StringTools;

typedef IniMap = Map<String, Map<String, String>>;

class IniUtil {
	public static inline function parseAsset(assetPath:String)
		return parseString(Assets.getText(assetPath));

	public static function parseString(data:String):IniMap {
		var res:Map<String, Map<String, String>> = [];
		parseStringToMap(res, data);
		return res;
	}

	static final flags:ConfigFlags = STRICT
		| SEMICOLON_COMMENTS
		| HASHTAG_COMMENTS
		| RAW_VALUES
		| QUOTED_NEWLINES;

	public static dynamic function errorHandler(err:IniError):Void {
		Logs.error("Ini parsing error: "+err);
	}

	public static function parseStringToMap(map:IniMap, data:String) {
		if(data == null) return;

		try {
			final ini = Ini.parse(data, flags, errorHandler);
			
			// root pairs
			copyPair(map, "Global", ini, false);
			
			for(section in ini.sections) {
				copyPair(map, section.name ?? "", section, true);
			}
		} catch(e) {
			Logs.error('Failed to parse ini: $e');
		}
	}

	static function copyPair(map:IniMap, name:String, section:Section, makeEmpty:Bool) {
		var cache = map.get(name);
		if(cache==null && makeEmpty) map.set(name, cache=[]);

		for(entry in section.entries) switch entry {
			case Pair(k,v,_) if(v != ""):
				if(cache == null) map.set(name, cache=[]);
				cache.set(k,v.replace("\r\n", "\n"));
			default: // ignore comments
		}
	}
}
package funkin.backend.utils;

import mini.Ini;
import mini.Section;
import mini.types.ConfigFlags;

typedef IniMap = Map<String, Map<String, String>>;

class IniUtil {
	public static inline function parseAsset(assetPath:String)
		return parseString(Assets.getText(assetPath));

	public static function parseString(data:String):IniMap {
		var res:Map<String, Map<String, String>> = [];
		parseStringToMap(res, data);
		return res;
	}

	static final flags = ConfigFlags.DEFAULT & ~ConfigFlags.STRICT;

	public static function parseStringToMap(map:IniMap, data:String) {
		if(data == null) return;

		try {
			final ini = Ini.parse(data, flags);
			
			// root pairs
			_copyKV(map, "Global", ini, false);
			
			for(section in ini.sections) {
				_copyKV(map, section.name ?? "", section, true);
			}
		} catch(e) {
			Logs.error('Failed to parse ini: $e');
		}
	}

	static function _copyKV(map:IniMap, name:String, section:Section, makeEmpty:Bool) {
		var cache = map.get(name);
		if(cache==null && makeEmpty) map.set(name, cache=[]);

		for(entry in section.entries) switch entry {
			case Pair(k,v,_):
				if(cache == null) map.set(name, cache=[]);
				cache.set(k,v);
			default: // ignore comments
		}
	}
}
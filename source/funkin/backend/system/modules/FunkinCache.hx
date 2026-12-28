package funkin.backend.system.modules;

import openfl.display.BitmapData;
import openfl.media.Sound;
import openfl.text.Font;
import openfl.utils.AssetCache;
#if lime
import lime.utils.Assets as LimeAssets;
#end

class FunkinCache extends AssetCache {
	public static var instance:FunkinCache;
	/**
		Internal
	**/
	@:noCompletion @:dox(hide) public var bitmapData2:Map<String, BitmapData>;

	/**
		Internal
	**/
	@:noCompletion @:dox(hide) public var font2:Map<String, Font>;

	/**
		Internal
	**/
	@:noCompletion @:dox(hide) public var sound2:Map<String, Sound>;

	public function new() {
		super();
		moveToSecondLayer();
		instance = this;
	}

	public static function init() {
		openfl.utils.Assets.cache = new FunkinCache();

		FlxG.signals.preStateSwitch.add(function() {
			instance.clearSecondLayer();
		});

		FlxG.signals.postStateSwitch.add(function() {
			instance.moveToSecondLayer();
		});
	}

	private static inline function promote<T>(layer:Map<String, T>, second:Map<String, T>, id:String):T {
		var hi:T = layer.get(id);
		if (hi != null)
			return hi;

		hi = second.get(id);
		if (hi != null) {
			second.remove(id);
			layer.set(id, hi);
		}

		return hi;
	}

	private static inline function remove<T>(layer:Map<String, T>, second:Map<String, T>, id:String):Bool {
		final remove:Bool = layer.remove(id);
		final remove2:Bool = second.remove(id);
		return remove || remove2;
	}

	public function moveToSecondLayer() {
		bitmapData2 = bitmapData;
		font2 = font;
		sound2 = sound;
		bitmapData = [];
		font = [];
		sound = [];
	}

	public function clearSecondLayer() {
		for (k=>b in bitmapData2) LimeAssets.cache.image.remove(k);
		for (k=>f in font2) LimeAssets.cache.font.remove(k);
		for (k=>s in sound2) LimeAssets.cache.audio.remove(k);

		bitmapData2.clear();
		font2.clear();
		sound2.clear();
	}

	/**
		Retrieves a cached BitmapData.

		@param	id	The ID of the cached BitmapData
		@return	The cached BitmapData instance
	**/
	public override function getBitmapData(id:String):BitmapData
		return promote(bitmapData, bitmapData2, id);

	/**
		Retrieves a cached Font.

		@param	id	The ID of the cached Font
		@return	The cached Font instance
	**/
	public override function getFont(id:String):Font
		return promote(font, font2, id);

	/**
		Retrieves a cached Sound.

		@param	id	The ID of the cached Sound
		@return	The cached Sound instance
	**/
	public override function getSound(id:String):Sound
		return promote(sound, sound2, id);

	/**
		Checks whether a BitmapData asset is cached.

		@param	id	The ID of a BitmapData asset
		@return	Whether the object has been cached
	**/
	public override function hasBitmapData(id:String):Bool
		return bitmapData.exists(id) || bitmapData2.exists(id);

	/**
		Checks whether a Font asset is cached.

		@param	id	The ID of a Font asset
		@return	Whether the object has been cached
	**/
	public override function hasFont(id:String):Bool
		return font.exists(id) || font2.exists(id);

	/**
		Checks whether a Sound asset is cached.

		@param	id	The ID of a Sound asset
		@return	Whether the object has been cached
	**/
	public override function hasSound(id:String):Bool
		return sound.exists(id) || sound2.exists(id);

	/**
		Removes a BitmapData from the cache.

		@param	id	The ID of a BitmapData asset
		@return	`true` if the asset was removed, `false` if it was not in the cache
	**/
	public override function removeBitmapData(id:String):Bool {
		#if lime
		LimeAssets.cache.image.remove(id);
		#end
		return remove(bitmapData, bitmapData2, id);
	}

	/**
		Removes a Font from the cache.

		@param	id	The ID of a Font asset
		@return	`true` if the asset was removed, `false` if it was not in the cache
	**/
	public override function removeFont(id:String):Bool {
		#if lime
		LimeAssets.cache.font.remove(id);
		#end
		return remove(font, font2, id);
	}

	/**
		Removes a Sound from the cache.

		@param	id	The ID of a Sound asset
		@return	`true` if the asset was removed, `false` if it was not in the cache
	**/
	public override function removeSound(id:String):Bool {
		#if lime
		LimeAssets.cache.audio.remove(id);
		#end
		return remove(sound, sound2, id);
	}
}

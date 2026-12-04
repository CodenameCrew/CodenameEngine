package funkin.game.modchart;

import foxlite.FoxScene;
import foxlite.FoxCamera;
import flixel.math.FlxAngle;
import flixel.math.FlxPoint;
import openfl.geom.Vector3D;
import funkin.game.modchart.drawing.QueuedDraw;
import funkin.game.modchart.drawing.ModchartDrawing;

// DOCUMENTATION PENDING
class ModchartManager extends FoxScene {
	public static var references:Map<String, Class<BaseModifier>>;
	public var storage:Array<Map<String, Float>> = [];
	public var aliases:Map<String, String> = [];

	public var madeRef:Map<String, Bool> = [];
	public var allMods:Array<BaseModifier> = [];

	public var curField:Int = 0;
	public var curLane:Int = 0;
	public var laneCount:Int = 1;

	public var drawer:ModchartDrawing;
	public var strumLines(get, never):FlxTypedGroup<StrumLine>;
	public var downscroll:Bool = false;

	static final digitRegex = ~/\d/g;

	public function new(strumLines:FlxTypedGroup<StrumLine>, downscroll:Bool) {
		foxlite.renderer.FoxRenderer.initLibs();
		super(FlxG.width, FlxG.height);

		this.downscroll = downscroll;
		drawer = new ModchartDrawing(this, strumLines);
		for (field in strumLines.members) {
			storage.push([]);
			laneCount = MathUtil.maxInt(laneCount, field.members.length, field.data.keyCount);
		}
	}
	override function destroy() {
		drawer.removeSignals();
		super.destroy();
	}

	public function get(name:String, ?field:Int = -1) {
		field = FlxMath.maxInt(field, 0);
		var target = adjustName(name);

		return target == null ? 0 : storage[field].get(target);
	}
	public function setNow(name:String, value:Float, ?field:Int = -1) {
		if (field < 0) {
			for (i in 0...storage.length)
				setNow(name, value, i);
			return;
		}

		var target = adjustName(name);
		if (target != null) {
			storage[field].set(target, value);
			updateActive(field);
		}
	}
	function setUnsafe(name:String, value:Float, field:Int) {
		storage[field].set(name, value);
		updateActive(field);
	}

	public function createCamera(fov:Float, ?autoAdd:Bool = true) {
		var cam = new FoxCamera();
		// literally looked into the vertex/matrix math in foxlite to figure this out
		cam.z = 1 / Math.tan((fov * 0.5) * FlxAngle.TO_RAD);
		cam.fov = fov;
		if (autoAdd)
			foxCameras.push(cam);
		return cam;
	}


	public function adjustName(name:String) {
		name = name.toLowerCase();
		if (storage[0].exists(name))
			return name;
		else if (aliases.exists(name))
			return aliases[name];
		else if (tryReference(name))
			return adjustName(name);
		return null;
	}
	public function tryReference(ref:String) {
		if (madeRef.exists(ref))
			return false;

		var getRef = ref;
		if (!references.exists(getRef)) {
			inline function fail() {
				madeRef.set(ref, false);
				return false;
			}

			if (digitRegex.match(getRef)) {
				var matchedOne = false;
				function digitMap(e) {
					final result = matchedOne ? "" : "%c";
					matchedOne = true;
					return result;
				}
				getRef = digitRegex.map(getRef, digitMap);
				if (!references.exists(getRef))
					return fail();
			} else
				return fail();
		}

		getInstance(references[getRef]);
		madeRef.set(ref, true);
		return true;
	}
	public function getInstance(cls:Class<BaseModifier>) {
		for (mod in allMods) {
			if (Std.isOfType(mod, cls))
				return mod;
		}
		return addMod(Type.createInstance(cls, [this]));
	}
	public function addMod(mod:BaseModifier) {
		var idx = allMods.length;
		while (idx > 0 && allMods[idx - 1].priority > mod.priority)
			--idx;
		allMods.insert(idx, mod);
		mod.ready();
		return mod;
	}

	public function updateActive(field:Int) {
		if (field < 0) {
			for (i in 0...storage.length)
				updateActive(i);
		} else {
			for (mod in allMods)
				mod.active[field] = mod.isActive(field);
		}
	}

	public function editVertex(vertex:Vector3D, queue:QueuedDraw) {
		for (mod in allMods) {
			if (mod.active[queue.fieldIndex] && mod.willEditVertex())
				mod.editVertex(vertex, queue);
		}
	}

	// leave it here for now
	// troll's rotateV3 but with reduced allocations
	static final cachePoint1:FlxPoint = new FlxPoint();
	static final cachePoint2:FlxPoint = new FlxPoint();
	public static function rotateVec(vec:Vector3D, x:Float, y:Float, z:Float) {
		cachePoint1.set(vec.x, vec.y).rotateByDegrees(z);
        cachePoint2.set(cachePoint1.x, vec.z).rotateByDegrees(y);

        var xSin = Math.sin(x * FlxAngle.TO_RAD);
        var xCos = Math.cos(x * FlxAngle.TO_RAD);

        vec.x = cachePoint2.x;
        vec.y = cachePoint2.y * xSin + cachePoint1.y * xCos;
        vec.z = cachePoint2.y * xCos - cachePoint1.y * xSin;
	}

	inline function get_strumLines()
		return drawer.strumLines;
}
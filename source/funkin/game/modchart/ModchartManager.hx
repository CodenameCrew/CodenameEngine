package funkin.game.modchart;

import foxlite.FoxScene;
import foxlite.FoxCamera;
import flixel.math.FlxAngle;
import flixel.math.FlxPoint;
import openfl.geom.Vector3D;
import funkin.game.modchart.drawing.QueuedDraw;
import funkin.game.modchart.drawing.ModchartDrawing;

typedef NodeFunc = (values:Array<Float>, Int) -> Array<Float>; // otherwise it dont look pretty
@:structInit class ModchartNode {
	public var inputs:Array<String>;
	public var outputs:Array<String>;
	public var references:Array<BaseModifier>;

	public var func:NodeFunc;
	public var alwaysRun:Bool;
}

class AttachmentLists {
	public var objects:Array<FlxSprite> = [];
	public var strums:Array<Strum> = [];

	public function add(object:FlxSprite, associatedStrum:Strum) {
		if (associatedStrum == null || object == null || !object.exists || !object.visible)
			return;

		objects.push(object);
		strums.push(associatedStrum);
		object.visible = false;
	}

	public function reshowObjects() {
		for (obj in objects)
			obj.visible = true;
	}

	public function reset() {
		objects.resize(0);
		strums.resize(0);
	}

	public function new() {}
}

// DOCUMENTATION PENDING
class ModchartManager extends FoxScene {
	public static var references:Map<String, Class<BaseModifier>>;
	public var storage:Array<Map<String, Float>> = [];
	public var aliases:Map<String, String> = [];

	public var madeRef:Map<String, Bool> = [];
	public var allMods:Array<BaseModifier> = [];
	public var nodes:Array<ModchartNode> = [];
	var auxDefaults:Map<String, Float> = [];
	
	public var cacheActive:Bool = false;
	public var cache:Array<Map<String, Float>> = [];
	var cacheKeys:Array<String> = [];

	public var curField:Int = 0;
	public var curLane:Int = 0;
	public var laneCount:Int = 1;

	public var drawer:ModchartDrawing;
	public var attachmentFuncs:Array<AttachmentLists->Void> = [];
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
			cache.push([]);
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
	public function set(name:String, value:Float, ?field:Int = -1) {
		if (field < 0) {
			for (i in 0...storage.length)
				set(name, value, i);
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

	public function makeAux(name:String, ?defValue:Float = 0.0) {
		registerModifier(name, defValue);
		auxDefaults.set(name, defValue);
	}
	public function makeNode(inputs:Array<String>, func:NodeFunc, ?outputs:Array<String>, ?alwaysRun:Bool = false) {
		var failedInputs:Array<String> = [];
		var failedOutputs:Array<String> = [];
		var references:Array<BaseModifier> = [];

		for (input in inputs) {
			tryReference(input);
			if (!storage[0].exists(input))
				failedInputs.push(input);
		}
		for (output in outputs) {
			tryReference(output);
			if (!storage[0].exists(output))
				failedOutputs.push(output);
			else if (madeRef[output]) {
				var hasInstance = false;
				for (ref in references) {
					if (Std.isOfType(ref, ModchartManager.references[output])) {
						hasInstance = true;
						break;
					}
				}

				if (!hasInstance)
					references.push(getInstance(ModchartManager.references[output]));
			}
		}

		if (failedInputs.length > 0 || failedOutputs.length > 0) {
			var str = failedInputs.length > 0 ? "Failed Inputs: " + Std.string(failedInputs) : "";
			if (failedOutputs.length > 0)
				str += (failedInputs.length > 0 ? " & Failed Outputs: " : "Failed Outputs: ") + Std.string(failedOutputs);

			Logs.error('Node($inputs -> $outputs) cannot be created: ' + str);
			return;
		}

		nodes.push({
			inputs: inputs,
			func: func,
			outputs: outputs,
			references: references,
			alwaysRun: alwaysRun
		});
	}

	public function addAttachmentFunc(func:AttachmentLists->Void) {
		if (func != null)
			attachmentFuncs.push(func);
	}
	public function addAttachmentGroup<T:FlxSprite>(group:Dynamic, getStrum:Int->T->Strum) {
		var members:Array<T> = null;
		var object:FlxBasic = null;
		if (group is Array) {
			members = cast group;
		} else if (group is FlxTypedGroup || group is FlxTypedSpriteGroup) {
			members = group.members; // it'll reflection grab right
			object = cast group;
		}

		if (members == null) {
			Logs.error('AttachmentGroup: $group must be an array/group of sprites.');
			return;
		} else if (getStrum == null) {
			Logs.error('AttachmentGroup: 2nd argument must be able to return an associated strum.');
			return;
		}

		attachmentFuncs.push(function(data:AttachmentLists) {
			if (object != null && (!object.exists || !object.visible))
				return;

			for (i in 0...members.length)
				data.add(members[i], getStrum(i, members[i]));
		});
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

	public function registerModifier(name:String, defValue:Float) {
		cacheKeys.push(name);
		for (map in storage)
			map.set(name, defValue);
	}
	public function transferCacheValues(from:Array<Map<String, Float>>, to:Array<Map<String, Float>>) {
		for (key in cacheKeys) {
			for (i in 0...from.length)
				to[i].set(key, from[i].get(key));
		}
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

	public function runNodes() {
		if (nodes.length <= 0)
			return false;

		transferCacheValues(storage, cache);

		for (node in nodes) {
			for (i in 0...storage.length) {
				var inputs = [];
				var canRun = node.alwaysRun;

				for (input in node.inputs) {
					var value = storage[i].get(input);
					canRun = canRun || value != auxDefaults.get(input);
					inputs.push(value);
				}

				if (!canRun)
					continue;

				var outputs = node.func(inputs, i);
				if (node.outputs == null || outputs == null)
					continue;

				for (o in 0...FlxMath.minInt(outputs.length, node.outputs.length))
					storage[i].set(node.outputs[o], outputs[o]);
				for (ref in node.references)
					ref.active[i] = ref.isActive(i);
			}
		}

		return true;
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
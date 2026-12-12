package funkin.game.modchart.drawing;

import flixel.math.FlxAngle;
import funkin.backend.system.Conductor;

/*
TODO:
- Create storage of FoxInstancedModels and allow notes to have a `mesh` variable for 3d notes
*/
@:access(funkin.game.modchart.ModchartManager)
@:access(funkin.game.Strum)
@:access(flixel.FlxCamera)
@:access(flixel.FlxBasic)
class ModchartDrawing {
	public var safeDrawing:Bool = true; // eh, why not
	public var parent:ModchartManager;

	public var queue:QueuedDraw = new QueuedDraw();
	public var models:Array<ModchartModel> = [];
	
	// set to 1 for testing rn
	public var holdSubdivisions:Int = 1;
	public var upperHoldAngle:Float = 0;
	public var lowerHoldAngle:Float = 0;
	public var upperHoldQueue:QueuedDraw = new QueuedDraw(); // i could maybe just use queue, but just in case
	public var lowerHoldQueue:QueuedDraw = new QueuedDraw();

	public var strumLines:FlxTypedGroup<StrumLine>;
	var __fieldsVisible:Bool = true;

	public function new(parent:ModchartManager, strumLines:FlxTypedGroup<StrumLine>) {
		this.parent = parent;
		this.strumLines = strumLines;

		FlxG.signals.preDraw.add(preDraw);
		FlxG.signals.postDraw.add(postDraw);
	}

	public function removeSignals() {
		FlxG.signals.preDraw.remove(preDraw);
		FlxG.signals.postDraw.remove(postDraw);
	}


	function drawStrum(strum:Strum, index:Int) {
		var angle = strum.getNotesAngle();
		if (angle != Strum.__lastNoteAngle) {
			Strum.__lastNoteAngle = angle;
			final result = FlxMath.fastSinCos((angle + 90) * flixel.math.FlxAngle.TO_RAD);
			Strum.__lastAngleSin = result.sin;
			Strum.__lastAngleCos = result.cos;
		}

		parent.curField = index;
		parent.curLane = strum.ID;

		queue.reset(0, parent.curLane, index, strumLines.members[index], strum);
		queue.speed = strum.getScrollSpeed();
		queue.strum = strum;
		if (parent.downscroll)
			queue.yMult *= -1;

		for (mod in parent.allMods) {
			if (mod.active[index])
				mod.edit(queue);
		}
		getModel(queue).buildFromQueue(queue);
	}

	function drawNote(note:Note, index:Int, ignoreHolds:Bool) {
		if (note.isSustainNote && ignoreHolds)
			return;

		final strum = note.__strum;
		if (strum == null)
			return; // dont bother

		var ogNoteX = note.x;
		var ogNoteY = note.y;
		var wasRelative = note.strumRelativePos;
		parent.curField = index;
		parent.curLane = note.strumID;

		if (wasRelative) {
			note.strumRelativePos = false;
			strum.updateNotePos(note);
		}

		/*
		currently sustain rendering
		- does not space correctly
		- does not apply rotation (on purpose, i need to adjust calculateAngle's result)
		- does not respect `clipRect`
		*/
		if (note.isSustainNote)
			drawSustain(note, strum, strum.getScrollSpeed(note), index);
		else {
			drawTap(note, strum, strum.getScrollSpeed(note), index);
			
			// if there were two sustains, the lines would ping pong to each other due to reuseQueue
			var sustain = note.nextNote;
			while (sustain != null && sustain.isSustainNote) {
				drawNote(sustain, index, false);
				sustain = sustain.nextSustain;
			}
		}

		note.setPosition(ogNoteX, ogNoteY);
		note.strumRelativePos = wasRelative;
	}
	function drawTap(tap:Note, strum:Strum, speed:Float, index:Int) {
		queue.reset((tap.strumTime - Conductor.songPosition) * 0.45 * speed, parent.curLane, index, strumLines.members[index], tap);
		queue.speed = speed;
		queue.note = tap;
		if (parent.downscroll)
			queue.yMult *= -1;

		for (mod in parent.allMods) {
			if (mod.active[index])
				mod.edit(queue);
		}
		queue.position.z += 2;
		getModel(queue).buildFromQueue(queue);
	}
	function drawSustain(sustain:Note, strum:Strum, speed:Float, index:Int) {
		var dist = (sustain.strumTime - Conductor.songPosition) * 0.45 * speed + sustain.height * 0.5; // add height here so we can subtract height to distance and call the setter
		var clipHeight = sustain.clipRect == null ? 0.0 : sustain.clipRect.height * sustain.scale.y;
		var div = 1 / holdSubdivisions;

		// hopefully these inlines make things less messy.....
		inline function makePoint(queue:QueuedDraw, subIndex:Int, calculateAngle:Bool, lastX:Float, lastY:Float, pixOffset:Float) {
			var heightOff = (sustain.height + sustain.gapFix) * div * subIndex + pixOffset;
			queue.reset(dist, parent.curLane, subIndex, strumLines.members[index], sustain);
			queue.offsetOriginalDistance(heightOff - sustain.height * 0.5);
			queue.speed = speed;
			queue.note = sustain;
			if (parent.downscroll)
				queue.yMult *= -1;

			for (mod in parent.allMods) {
				if (mod.active[index])
					mod.edit(queue);
			}
			queue.position.z -= 1;

			if (!calculateAngle)
				return 0.0;

			return 0.0;//Math.atan2(queue.position.y - lastY, queue.position.x - lastX) * FlxAngle.TO_DEG;
		}
		inline function swapQueues() {
			var ogLower = lowerHoldQueue;
			lowerHoldQueue = upperHoldQueue;
			upperHoldQueue = ogLower;
			upperHoldAngle = lowerHoldAngle;
		}
		inline function inBetweenHoldAngle()
			return FlxMath.lerp(CoolUtil.getClosestAngle(lowerHoldAngle, upperHoldAngle), lowerHoldAngle, 0.5);
		
		var reuseQueue = sustain.prevNote != null && sustain.prevNote.isSustainNote && sustain.prevNote.exists;
		var startIndexFloat = holdSubdivisions - holdSubdivisions * (sustain.height - clipHeight) / sustain.height;
		var startIndex = Math.floor(startIndexFloat);
		if (reuseQueue) {
			swapQueues();
			upperHoldQueue.object = sustain;
			upperHoldQueue.note = sustain;
			@:privateAccess upperHoldQueue.frame = sustain._frame;
		} else
			upperHoldAngle = makePoint(upperHoldQueue, startIndex, false, 0, 0, clipHeight * holdSubdivisions * (startIndexFloat - startIndex));
		lowerHoldAngle = makePoint(lowerHoldQueue, startIndex + 1, true, upperHoldQueue.position.x, upperHoldQueue.position.y, 0);

		var model = getModel(upperHoldQueue);
		if (startIndex < holdSubdivisions) {
			model.lineFromQueue(
				upperHoldQueue,
				upperHoldQueue.frame.frame.y,
				reuseQueue ? inBetweenHoldAngle() : lowerHoldAngle,
				false
			);
		}

		for (i in startIndex...holdSubdivisions) {
			swapQueues();
			if (i != holdSubdivisions - 1 || sustain.nextSustain != null)
				lowerHoldAngle = makePoint(lowerHoldQueue, i + 2, true, upperHoldQueue.position.x, upperHoldQueue.position.y, 0);

			model.lineFromQueue(
				upperHoldQueue,
				sustain.frame.frame.y + (sustain.frame.frame.height * div * (i + 1)),
				inBetweenHoldAngle(),
				true
			);
		}
	}

	function getModel(queue:QueuedDraw) {
		var emptyModel = null;
		var tex = ModchartModel.getTex(queue);
		for (model in models) {
			if (model.vertexCount <= 0) {
				emptyModel ??= model;
				continue;
			}

			if (model.curTex == tex)
				return model;
		}

		if (emptyModel == null) {
			emptyModel = new ModchartModel(parent);
			models.push(emptyModel);
			parent.add(emptyModel);
		}
		return emptyModel;
	}

	function tryPreperations() {
		// store the strumlines' visibility and if this is visible, hide it internally
		__fieldsVisible = strumLines.visible;
		strumLines.visible = !parent.visible && __fieldsVisible;

		var oldDefaultCams = FlxCamera._defaultCameras;
		if (parent._cameras != null)
			FlxCamera._defaultCameras = parent._cameras;

		for (i in 0...strumLines.members.length) {
			var field = strumLines.members[i];
			if (!field.visible)
				continue;

			var oldDefaultCams = FlxCamera._defaultCameras;
			if (field._cameras != null)
				FlxCamera._defaultCameras = field._cameras;

			field.resetStrumPositions();
			for (strum in field.members)
				drawStrum(strum, i);
			field.notes.forEachAlive(drawNote.bind(_, i, true));

			FlxCamera._defaultCameras = oldDefaultCams;
		}

		FlxCamera._defaultCameras = oldDefaultCams;
	}
	function preDraw() {
		if (!safeDrawing)
			tryPreperations();
		else {
			try {
				tryPreperations();
			} catch (e) {
				Logs.error("Modchart Rendering has failed!\n" + e.details() + "\n\nEvacuating Modchart.");
				removeSignals();
			}
		}
	}
	function postDraw() {
		// i can trust you to not crash right
		strumLines.visible = __fieldsVisible;
	}
}
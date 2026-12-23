package funkin.game.modchart.drawing;

import flixel.math.FlxAngle;
import funkin.backend.system.Conductor;
import funkin.game.modchart.ModchartManager;

/*
TODO:
- Create storage of FoxInstancedModels and allow notes to have a `mesh` variable for 3d notes
*/
@:access(funkin.game.modchart.ModchartManager)
@:access(funkin.game.Strum)
@:access(funkin.game.Note)
@:access(flixel.FlxCamera)
@:access(flixel.FlxBasic)
class ModchartDrawing {
	public var safeDrawing:Bool = true; // eh, why not
	public var parent:ModchartManager;

	public var queue:QueuedDraw = new QueuedDraw();
	public var attachQueue:QueuedDraw = new QueuedDraw();
	public var models:Array<ModchartModel> = [];
	
	public var holdSubdivisions:Int = 8;
	public var upperHoldAngle:Float = 0;
	public var lowerHoldAngle:Float = 0;
	public var upperHoldQueue:QueuedDraw = new QueuedDraw(); // i could maybe just use queue, but just in case
	public var lowerHoldQueue:QueuedDraw = new QueuedDraw();

	public var strumLines:FlxTypedGroup<StrumLine>;
	public var attachLists:AttachmentLists = new AttachmentLists();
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
		if (!strum.visible)
			return;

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

		inline function ratio(from:Float, to:Float)
			return from == 0 || to == 0 ? 0 : (to / from);

		for (i in 0...attachLists.objects.length) {
			if (attachLists.strums[i] != strum)
				return;
			final mem = attachLists.objects[i];

			attachQueue.copyFrom(queue);
			attachQueue.position.x += (mem.x + mem.width * 0.5) - (strum.x + strum.width * 0.5);
			attachQueue.position.y += (mem.y + mem.height * 0.5) - (strum.y + strum.height * 0.5);
			attachQueue.position.z += 3;

			attachQueue.scale.x *= ratio(strum.scale.x, mem.scale.x);
			attachQueue.scale.y *= ratio(strum.scale.y, mem.scale.y);
			attachQueue.rotation.z += mem.angle - strum.angle;

			attachQueue.color.redMultiplier *= ratio(strum.colorTransform.redMultiplier, mem.colorTransform.redMultiplier);
			attachQueue.color.greenMultiplier *= ratio(strum.colorTransform.greenMultiplier, mem.colorTransform.greenMultiplier);
			attachQueue.color.blueMultiplier *= ratio(strum.colorTransform.blueMultiplier, mem.colorTransform.blueMultiplier);
			attachQueue.color.alphaMultiplier *= ratio(strum.colorTransform.alphaMultiplier, mem.colorTransform.alphaMultiplier);

			attachQueue.object = mem;
			@:privateAccess attachQueue.frame = mem._frame;
			getModel(attachQueue).buildFromQueue(attachQueue);
		}
	}

	// ignoreHolds is because if there were two sustains, the lines would ping pong to each other due to reuseQueue
	function drawNote(note:Note, index:Int, ignoreHolds:Bool) {
		if (!note.visible || ((note.isSustainNote && note.prevNote.exists) && ignoreHolds))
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
		- does not rotate properly on sustain tops
		  i think it has to do with how some calculations are discarded with reuseQueue
		*/
		if (note.isSustainNote)
			drawSustain(note, strum, strum.getScrollSpeed(note), index);
		else
			drawTap(note, strum, strum.getScrollSpeed(note), index);

		var sustain = note.isSustainNote ? note.nextSustain : note.nextNote;
		if (sustain != null && sustain.isSustainNote)
			drawNote(sustain, index, false);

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
		var dist = (sustain.strumTime - Conductor.songPosition) * 0.45 * speed;
		var div = 1 / holdSubdivisions;

		inline function swapQueues() {
			var ogLower = lowerHoldQueue;
			lowerHoldQueue = upperHoldQueue;
			upperHoldQueue = ogLower;
			upperHoldAngle = lowerHoldAngle;
		}
		inline function inBetweenHoldAngle()
			return FlxMath.lerp(CoolUtil.getClosestAngle(lowerHoldAngle, upperHoldAngle), lowerHoldAngle, 0.5);
		
		var reuseQueue = sustain.prevNote != null && sustain.prevNote.isSustainNote && sustain.prevNote.exists;
		var startIndex = Math.floor(holdSubdivisions * Math.max(sustain.__lastSustainClipT, 0));
		if (reuseQueue) {
			upperHoldQueue.object = sustain;
			upperHoldQueue.note = sustain;
			@:privateAccess upperHoldQueue.frame = sustain._frame;
		} else
			upperHoldAngle = calcHoldPoint(false, sustain.height * Math.max(sustain.__lastSustainClipT, 0), index, dist, speed, sustain);
		lowerHoldAngle = calcHoldPoint(true, (sustain.height + sustain.gapFix) * div * (startIndex + 1), index, dist, speed, sustain);

		var model = getModel(upperHoldQueue);
		if (startIndex < holdSubdivisions) {
			model.lineFromQueue(
				upperHoldQueue,
				reuseQueue ? inBetweenHoldAngle() : lowerHoldAngle,
				upperHoldQueue.frame.frame.y,
				false
			);
		} else
			swapQueues();

		for (i in startIndex...holdSubdivisions) {
			swapQueues();
			var prepNextQueue = i != holdSubdivisions - 1;
			if (prepNextQueue)
				lowerHoldAngle = calcHoldPoint(true, (sustain.height + sustain.gapFix) * div * (i + 2), index, dist, speed, sustain);

			model.lineFromQueue(
				upperHoldQueue,
				prepNextQueue ? inBetweenHoldAngle() : upperHoldAngle,
				sustain.frame.frame.y + (sustain.frame.frame.height * div * (i + 1)),
				true
			);
		}
	}

	function calcHoldPoint(forLower:Bool, heightOffset:Float, field:Int, baseDist:Float, baseSpeed:Float, hold:Note) {
		baseDist += hold.height * 0.5; // add height here so we can subtract height to distance and call the setter

		final queue = forLower ? lowerHoldQueue : upperHoldQueue;
		queue.reset(baseDist, parent.curLane, field, strumLines.members[field], hold);
		queue.offsetOriginalDistance(heightOffset - (hold.height + hold.gapFix) * 0.5);
		queue.speed = baseSpeed;
		queue.note = hold;
		if (parent.downscroll)
			queue.yMult *= -1;

		for (mod in parent.allMods) {
			if (mod.active[field])
				mod.edit(queue);
		}
		queue.position.z += 1;

		if (!forLower)
			return 0.0;

		return Math.atan2(queue.position.y - upperHoldQueue.position.y, queue.position.x - upperHoldQueue.position.x) * FlxAngle.TO_DEG + (queue.yMult < 0 ? 90 : -90);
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
		
		attachLists.reset();
		for (func in parent.attachmentFuncs)
			func(attachLists);

		var oldDefaultCams = FlxCamera._defaultCameras;
		if (parent._cameras != null)
			FlxCamera._defaultCameras = parent._cameras;

		var cacheActive = parent.runNodes();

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

		if (cacheActive)
			parent.transferCacheValues(parent.cache, parent.storage);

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
		attachLists.reshowObjects();
	}
}
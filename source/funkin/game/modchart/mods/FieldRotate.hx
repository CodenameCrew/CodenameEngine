package funkin.game.modchart.mods;

import openfl.geom.Vector3D;

class FieldRotate extends BaseModifier {
	var fieldX:ModifierFloat = 0;
	var fieldY:ModifierFloat = 0;
	var fieldZ:ModifierFloat = 0;

	var localPitch:LaneModValue = new LaneModValue("localpitch", "");
	var localYaw:LaneModValue = new LaneModValue("localyaw", "");
	var localRoll:LaneModValue = new LaneModValue("localroll", "");

	var pitch:LaneModValue = new LaneModValue("pitch", "");
	var yaw:LaneModValue = new LaneModValue("yaw", "");
	var roll:LaneModValue = new LaneModValue("roll", "");

	public function new(parent:ModchartManager) {
		super(parent, 10);
	}

	final screenCenter:Vector3D = new Vector3D();
	override function willEditVertex():Bool {return true;}
	override function editVertex(vertex:Vector3D, queue:QueuedDraw) {
		vertex.x += fieldX;
		vertex.y += fieldY;
		vertex.z += fieldZ;

		final localX = localPitch.addBoth(queue.lane);
		final localY = localYaw.addBoth(queue.lane);
		final localZ = localRoll.addBoth(queue.lane);

		if (MathUtil.notEqual(localX, 0) || MathUtil.notEqual(localY, 0) || MathUtil.notEqual(localZ, 0)) {
			vertex.decrementBy(queue.fieldCenter);
			ModchartManager.rotateVec(vertex, localX, localY, localZ);
			vertex.incrementBy(queue.fieldCenter);
		}


		final centerX = pitch.addBoth(queue.lane);
		final centerY = yaw.addBoth(queue.lane);
		final centerZ = roll.addBoth(queue.lane);

		if (MathUtil.notEqual(centerX, 0) || MathUtil.notEqual(centerY, 0) || MathUtil.notEqual(centerZ, 0)) {
			// some mods may subject this size to change sooooo
			screenCenter.setTo(FlxG.width * 0.5, FlxG.height * 0.5, 0);
			vertex.decrementBy(screenCenter);
			ModchartManager.rotateVec(vertex, centerX, centerY, centerZ);
			vertex.incrementBy(screenCenter);
		}
	}
}
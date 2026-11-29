package funkin.game.modchart.mods;

import openfl.geom.Vector3D;

class Zoom extends BaseModifier {
	var zoom:ModifierFloat = 1;
	var zoomX:ModifierFloat = 1;
	var zoomY:ModifierFloat = 1;
	var mini:ModifierFloat = 0;

	var centerZoom:ModifierFloat = 1;
	var centerZoomX:ModifierFloat = 1;
	var centerZoomY:ModifierFloat = 1;
	var centerMini:ModifierFloat = 0;

	public function new(parent:ModchartManager) {
		super(parent, 10);
	}

	final screenCenter:Vector3D = new Vector3D();
	override function edit(queue:QueuedDraw) {
		final mainZoom = zoom - mini * 0.5;
		final mainZoomX = mainZoom * zoomX;
		final mainZoomY = mainZoom * zoomY;

		queue.position.decrementBy(queue.fieldCenter);
		queue.position.x *= mainZoomX;
		queue.position.y *= mainZoomY;
		queue.scale.x *= mainZoomX;
		queue.scale.y *= mainZoomY;
		queue.position.incrementBy(queue.fieldCenter);


		final centerZoom = centerZoom - centerMini * 0.5;
		final centerZoomX = centerZoom * centerZoomX;
		final centerZoomY = centerZoom * centerZoomY;

		// some mods may subject this size to change sooooo
		screenCenter.setTo(FlxG.width * 0.5, FlxG.height * 0.5, 0);
		queue.position.decrementBy(screenCenter);
		queue.position.x *= centerZoomX;
		queue.position.y *= centerZoomY;
		queue.scale.x *= centerZoomX;
		queue.scale.y *= centerZoomY;
		queue.position.incrementBy(screenCenter);
	}
}
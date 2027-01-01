package funkin.editors.ui;

import openfl.geom.Rectangle;
import flixel.math.FlxRect;

class UITextSelection extends FlxTypedGroup<UISliceSprite> {
	public var minY = Math.NEGATIVE_INFINITY;
	public var maxY = Math.POSITIVE_INFINITY;

	public var dirty = false;
	public var start(default, set) = 0;
	public var end(default, set) = 0;

	final lines:Array<FlxRect> = [];
	final box:UISliceSprite;
	final label:UIText;

	public function new(box:UISliceSprite, label:UIText) {
		super();

		this.box = box;
		this.label = label;
	}

	@:noCompletion final __rect = new Rectangle();

	@:dox(hide) override function draw():Void {
		if (dirty) {
			dirty = false;
			__release();

			for (i in start...end) {
				__rect.setEmpty();
				@:privateAccess label.textField.__getCharBoundaries(i, __rect);

				if (__rect.height <= 0) continue;

				final lastLine = lines[lines.length - 1];
				if (lastLine != null && Math.abs(lastLine.y - __rect.y) < 1) {
					lastLine.width = __rect.right - lastLine.x;
				} else {
					lines.push(FlxRect.get(__rect.x, __rect.y, __rect.width, __rect.height));
				}
			}

			forEachAlive(spr -> spr.kill());

			for (line in lines) {
				final spr = recycle(null, __factory);
				spr.bWidth = Std.int(line.width);
				spr.alpha = .45;
			}
		}

		for (i => line in lines) {
			final spr = members[i];
			spr.follow(box, label.x - box.x + line.x, label.y - box.y + line.y);

			final top = Math.max(spr.y, minY);
			final bottom = Math.min(spr.y + line.height, maxY);
			spr.visible = bottom - top >= 2;
			spr.y = top;
			spr.bHeight = Std.int(bottom - top);
		}

		super.draw();
	}

	@:noCompletion function __factory():UISliceSprite {
		// stolen from charting state
		final spr = new UISliceSprite(0, 0, 2, 2, 'editors/ui/selection');
		spr.incorporeal = true;
		return spr;
	}

	@:noCompletion function __release():Void {
		for (line in lines) line.put();
		lines.resize(0);
	}

	///

	@:noCompletion inline function set_end(val:Int):Int {
		if (val != end) dirty = true;
		return end = val;
	}

	@:noCompletion inline function set_start(val:Int):Int {
		if (val != start) dirty = true;
		return start = val;
	}

	@:dox(hide) override function destroy():Void {
		__release();
		super.destroy();
	}
}

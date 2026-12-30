package funkin.backend.system.framerate;

import funkin.backend.scripting.ModState;
import funkin.backend.system.macros.StringMacro;

class FlixelInfo extends FramerateCategory {
	public function new() {
		super("Flixel Info");
		visible = Options.fpsCounterFlixel;
	}

	public override function __enterFrame(t:Float) {
		if (alpha <= 0.05 || !visible) return;

		@:privateAccess {
			var c:Int = Lambda.count(FlxG.bitmap._cache);
			var buf = new StringBuf();
			#if cpp
			var bitmapMemUsage:cpp.Float64 = untyped __cpp__("(double)(unsigned long long){0}", FlxG.bitmap.memoryUsage);
			#else
			var bitmapMemUsage = (bitmapMemUsage.high >>> 0) * 4294967296.0 + (bitmapMemUsage.low >>> 0);
			#end

			if((FlxG.state is ModState)) {
				var state:ModState = cast FlxG.state;
				StringMacro.addLine(buf, 'Mod State: ${state.scriptName}');
			} else {
				StringMacro.addLine(buf, 'State: ${Type.getClassName(Type.getClass(FlxG.state))}');
			}
			StringMacro.addLine(buf, '\nObject Count: ${FlxG.state.members.length}');
			StringMacro.addLine(buf, '\nCamera Count: ${FlxG.cameras.list.length}');
			StringMacro.addLine(buf, '\nBitmaps Count: ${c}');
			StringMacro.addLine(buf, '\nSounds Count: ${FlxG.sound.list.length}');
			StringMacro.addLine(buf, '\nFlxG.game Childs Count: ${FlxG.game.numChildren}');
			StringMacro.addLine(buf, '\nBitmaps Memory: ${#if cpp CoolUtil.getSizeString64 #else CoolUtil.getSizeString #end(bitmapMemUsage)}');
			if(FlxG.renderBlit) {
				StringMacro.addLine(buf, '\nBlitting Render: true');
			}
			#if FLX_POINT_POOL
			//var points = flixel.math.FlxPoint.FlxBasePoint.pool;
			//StringMacro.addLine(buf, '\nPoint Count: ', points._count, ' | +', points.made, ' | -', points.gotten, ' | ', points.balance, ' | >', points.putted);
			//StringMacro.addLine(buf, '\nPoint Count: ', points._count);
			#end
			_text = buf.toString();
		}

		this.text.text = _text;
		super.__enterFrame(t);
	}
}
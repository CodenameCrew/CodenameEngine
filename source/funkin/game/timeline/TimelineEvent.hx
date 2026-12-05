package funkin.game.timeline;

class TimelineEvent {
	public var time:Float;
	public var duration:Float;
	public var ease:EaseFunction;

	var started:Bool = false;

	public dynamic function onStart(ev:TimelineEvent) {}
	public dynamic function onComplete(ev:TimelineEvent) {}

	public function start() {onStart(this);}
	public function tick(percent:Float, beat:Float) {}

	public function run(time:Float, beat:Float) {
		if (!started) {
			started = true;
			start();
		}
		if (duration <= 0) {
			tick(1, beat);
			return true;
		}

		var percent = Math.min((time - this.time) / duration, 1);
        tick(ease(percent), beat);
		return time - this.time >= duration;
	}

	public function new(time:Float, duration:Float, ease:EaseFunction) {
		this.time = time;
		this.duration = duration;
		this.ease = ease;
	}
}
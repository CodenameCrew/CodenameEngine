import flixel.addons.effects.FlxTrail;

function gamePostCreate() {
	PlayState.instance.insert(PlayState.instance.members.indexOf(this), new FlxTrail(this, null, 4, 0.4, 0.3, 0.069));
	disableScript();
}
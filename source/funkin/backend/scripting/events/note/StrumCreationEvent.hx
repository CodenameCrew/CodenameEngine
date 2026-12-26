package funkin.backend.scripting.events.note;

import funkin.game.Strum;

final class StrumCreationEvent extends CancellableEvent {
	@:dox(hide) public var __doAnimation = true;


	/**
	 * The strum that is being created
	 */
	public var strum:Strum;

	/**s
	 * Player ID
	 */
	public var player:Int;

	/**
	 * Strum ID, for the sprite.
	 */
	public var strumID:Int;

	/**
	 * Animation prefix (`left` = `arrowLEFT`, `left press`, `left confirm`).
	 */
	public var animPrefix:String;

	/**
	 * Frame rate used by the strum animations. Defaults to 24.
	 */
	public var strumFPS:Float;

	/**
	 * Whether the `static` animation loops. Defaults to true.
	 */
	public var staticLooped:Bool;

	/**
	 * Whether the `pressed` animation loops. Defaults to false.
	 */
	public var pressedLooped:Bool;

	/**
	 * Whether the `confirm` animation loops. Defaults to false.
	 */
	public var confirmLooped:Bool;

	/**
	 * Sprite path, in case you only want to change the sprite.
	 */
	public var sprite:String = "game/notes/default";

	/**
	 * Cancels the animation that makes the strum "land" in the strumline.
	 */
	public function cancelAnimation() {__doAnimation = false;}
	@:dox(hide) public function preventAnimation() {cancelAnimation();}
}
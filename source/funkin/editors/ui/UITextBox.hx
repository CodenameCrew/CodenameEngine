package funkin.editors.ui;

import flixel.math.FlxPoint;
import lime.ui.KeyCode;
import lime.ui.KeyModifier;
import flixel.math.FlxMath;
import flixel.math.FlxRect;
import openfl.desktop.Clipboard;
import openfl.geom.Rectangle;

class UITextBox extends UISliceSprite implements IUIFocusable {
	public var label:UIText;

	public var position:Int = 0;
	public var multiline:Bool = false;
	public var caretSpr:FlxSprite;
	public var selectionSpr:UISliceSprite;
	public var scrollBar:UIScrollBar;
	public var onChange:String->Void;
	
	var __lastPosition = -1;
	var __selectionSprs:Array<UISliceSprite> = [];
	var __wasFocused:Bool = false;
	var __anchor:Int = -1; // the position of where the selection started, -1 if nothing
	var __dragging:Bool = false;

	public function new(x:Float, y:Float, text:String = "", width:Int = 320, height:Int = 32, multiline:Bool = false, small:Bool = false) {
		super(x, y, width, height, 'editors/ui/inputbox${small ? "-small" : ""}');

		label = new UIText(0, 0, width, text, small ? 12 : 15);
		members.push(label);
		
		members.push(selectionSpr = makeSelectionSprite());
		__selectionSprs.push(selectionSpr);

		caretSpr = new FlxSprite(0, 0);
		caretSpr.makeGraphic(1, 1, -1);
		caretSpr.scale.set(1, label.size);
		caretSpr.updateHitbox();
		members.push(caretSpr);
		this.multiline = multiline;
		position = text.length;

		#if REGION // scrollbar
		if(multiline) {
			// stop the text from going under the bar
			label.fieldWidth = width - SCROLLBAR_WIDTH - 4;
			scrollBar = new UIScrollBar(0, 0, 1, 0, 1, SCROLLBAR_WIDTH, height - PADDING * 2);
			//scrollBar.onChange = v -> __scroll = v;
			scrollBar.visible = scrollBar.active = false;
			members.push(scrollBar);
		}
		#end

		cursor = IBEAM;
	}

	var cacheRect:Rectangle = new Rectangle();

	// https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setdoubleclicktime
	static inline final DOUBLE_CLICK_SELECT_GRACE_MS = 500;
	var __prevClickMs:Float = -1000;
	
	// should cover most OS-based key repeat gaps 
	static inline final CARET_ACTIVE_MS = 400;
	var __lastCaretActivityMs:Float = -1000;
	inline function __stampCaretActivity() __lastCaretActivityMs = FlxG.game.ticks;

	public override function update(elapsed:Float) {
		final overBar = scrollBar != null && scrollBar.visible && (scrollBar.hovered || scrollBar.thumb.hovered || scrollBar.isScrolling); //ok
		if(overBar && focused) UIState.state.dragFocus = this;

		if (!overBar && selectable && hovered && FlxG.mouse.justPressed && __lastDrawCameras.length > 0) {
			var index = __getIndexAtMouse();
			// shift + click extends from where the caret was
			if (focused && FlxG.keys.pressed.SHIFT) {
				if (__anchor < 0)
					__anchor = position;
			} else
				__anchor = index;
			position = index;
			__dragging = true;

			UIState.state.dragFocus = this;

			// customizable grace time via flags?
			if(FlxG.game.ticks - __prevClickMs < DOUBLE_CLICK_SELECT_GRACE_MS) {
				selectAll();
				__dragging = false;
				__prevClickMs = -1000; // reset
			} else {
				__prevClickMs = FlxG.game.ticks;
			}
		} else if (__dragging) {
			__stampCaretActivity();
			position = __getIndexAtMouse();
			if (!FlxG.mouse.pressed)
				__dragging = false;
		}

		final wasHovered:Bool = hovered;
		super.update(elapsed); // super update sets hovered to false

		var selected = selectable && focused;
		if (autoAlpha) {
			if (selectable) {
				alpha = label.alpha = 1;
			} else {
				alpha = label.alpha = 0.4;
			}
		}

		// empty labels USUALLY(?) have no height
		final off = multiline ? 4 : ((bHeight - Math.max(label.height, label.size + 4)) / 2);
		
		label.follow(this, label.autoSize ? (bWidth - label.textField.width) / 2 : 4, off);
		framesOffset = (selected ? 18 : (hovered ? 9 : 0));
		@:privateAccess {
			if (selected) {
				if (!__wasFocused) {
					FlxG.stage.window.textInputEnabled = true;
					__wasFocused = true;

					// if a state changes the text,clear the histroy
					if(label.text != __textBefore) {
						changeHistory.clear();
						__textBefore = label.text;
						__lastDelta = 0;
					}
				}

				position = Std.int(CoolUtil.bound(position, 0, label.text.length));
				this.__recordChange();
				
				final isCaretActive = __dragging || (FlxG.game.ticks - __lastCaretActivityMs) < CARET_ACTIVE_MS; 
				caretSpr.alpha = (!hasSelection() && (isCaretActive || (FlxG.game.ticks % 666) >= 333)) ? 1 : 0; // so fast

				final caretRect = __getCaretRects()[Std.int(CoolUtil.bound(position, 0, label.text.length))];
				caretSpr.follow(this, 4 + caretRect.x, off + caretRect.y);
			} else {
				if (__wasFocused) {
					// dont disable typing if another text box took focus
					if(!(UIState.state.currentFocus is UITextBox)) {
						FlxG.stage.window.textInputEnabled = false;
					}
					__wasFocused = false;
					__anchor = -1;
					__lastCaretActivityMs = -1000;
					if (onChange != null)
						onChange(label.text);
				}
				caretSpr.alpha = 0;
			}
		}

		__updateSelectionSprite();

		if(scrollBar != null) __updateScroller(overBar, wasHovered);
	}

	#if REGION // scrollbar
	
	static inline final SCROLLBAR_WIDTH:Int = 18;
	static inline final PADDING = 2;
	//static inline final MIN_THUMB

	var __scroll:Float = 0;

	var __barDragging:Bool = false;
	var __grabY:Float = 0;
	var __grabScroll:Float = 0;

	var __clip:FlxRect = new FlxRect();
	var __barClip:FlxRect = new FlxRect();

	function __updateScroller(overBar:Bool, hovered:Bool) {
		inline function __withinView(top:Float,height:Float):Bool {
			return top >= y + PADDING - 2 && top + height <= y + bHeight - PADDING + 2;
		}

		final rects = __getCaretRects();
		final viewHeight:Float = bHeight - PADDING * 2;
		final maxScroll = Math.max(0, rects[rects.length - 1].bottom + 2 - viewHeight);

		if(position != __lastPosition) {
			final caret = rects[Std.int(CoolUtil.bound(position, 0, rects.length - 1))];
			if(caret.y - 2 < __scroll) __scroll = caret.y - 2;
			if(caret.bottom > __scroll + viewHeight) __scroll = caret.bottom - viewHeight;
			__lastPosition = position;
		}

		if((hovered || overBar) && FlxG.mouse.wheel != 0) {
			__scroll -= FlxG.mouse.wheel * rects[0].height * 3;
		}

		#if REGION // fixes the weird scrolling bug
		if(scrollBar.isScrolling) {
			final cam = __lastDrawCameras[0];
			final mouse = FlxG.mouse.getViewPosition(cam, FlxPoint.get());
			final mouseY = mouse.y + cam.scroll.y * scrollFactor.y;
			mouse.put();

			final ratio = (maxScroll + viewHeight) / scrollBar.height;

			if(!__barDragging) {
				__barDragging = true;

				final clicked = FlxMath.remapToRange(mouseY, scrollBar.y, scrollBar.y + scrollBar.height, 0, maxScroll + viewHeight);
				if (clicked < __scroll || clicked > __scroll + viewHeight) {
					__scroll = clicked - viewHeight / 2;
				}

				__grabY = mouseY;
				__grabScroll = CoolUtil.bound(__scroll, 0, maxScroll);
			}
			__scroll = __grabScroll + (mouseY - __grabY) * ratio;
		} else __barDragging = false;
		#end

		__scroll = CoolUtil.bound(__scroll, 0, maxScroll);

		label.y -= __scroll;
		__clip.set(0, __scroll, label.width, viewHeight);
		label.clipRect = __clip;

		if(focused &&  selectable) {
			caretSpr.y -= __scroll;
			caretSpr.visible = __withinView(caretSpr.y, rects[0].height);
		}

		for(spr in __selectionSprs) {
			if(!spr.visible) continue;

			final top = Math.max(spr.y - __scroll, y + PADDING);
			final bottom = Math.min(spr.y - __scroll + spr.bHeight, y + bHeight - PADDING);
			spr.visible = bottom-top >= 2;
			spr.y = top;
			spr.bHeight = Std.int(bottom - top);
		}

		scrollBar.visible = scrollBar.active = maxScroll > 0;
		scrollBar.follow(this, bWidth - SCROLLBAR_WIDTH - 2, PADDING);

		#if REGION // clip the scrollbar too :sob:
		// todo: rewrite this to clip the scrollbar to the box's inner area instead
		final innerHeight = Math.max(0, bHeight - PADDING * 2);
		__barClip.set(0, 0, SCROLLBAR_WIDTH, innerHeight);
		scrollBar.clipRect = __barClip;
		#end

		scrollBar.size = viewHeight / 1.5;
		scrollBar.start = __scroll - scrollBar.size / 2;
		scrollBar.length = maxScroll + 1;
	}
	#end

	#if REGION // redo/undo stuffs
	public var changeHistory = new UndoList<TextChange>();

	var __textBefore:String = null;
	var __caretBefore:Int = 0;
	var __anchorBefore:Int = -1;
	// how much (length) the label has changed since the last recorded change
	var __lastDelta:Int = 0;

	function __recordChange() {
		final anchor = hasSelection() ? __anchor : -1;
		
		if(__textBefore == null) {
			__textBefore = label.text;
			__caretBefore = position;
			__anchorBefore = anchor;
			return;
		}

		if(label.text != __textBefore) {
			final delta = label.text.length - __textBefore.length;
			final change:Null<TextChange> = changeHistory.undoList[0];

			// group stuffs
			if (change != null
				&& __anchorBefore < 0
				&& change.anchorBefore < 0
				&& Math.abs(delta) == 1 // yo, i keep accidentally typing `Maths` instead of `Math` QwQ - orbl
				&& delta == __lastDelta
				&& change.caretAfter == __caretBefore
				&& !(delta == 1 && label.text.charAt(position - 1) == " "))
			{
				change.textAfter = label.text;
				change.caretAfter = position;
			} else {
				changeHistory.addToUndo({
					textBefore: __textBefore,
					caretBefore: __caretBefore,
					anchorBefore: __anchorBefore,
					textAfter: label.text,
					caretAfter: position
				});
			}

			__lastDelta = delta;
			__textBefore = label.text;
		}
		
		__caretBefore = position;
		__anchorBefore = anchor;
	}
	#end

	#if REGION // caret positioning
	// updates `cacheRect` with the bounds of the character at
	// `index`, and returns if anything changes.
	function __getCharacterRect(index:Int):Bool {
		cacheRect.setEmpty();
		@:privateAccess label.textField.__getCharBoundaries(index, cacheRect);
		return cacheRect.height > 0;
	}

	inline function __isNewline(char:String):Bool {
		return char == "\n" || char == "\r"; // yes
	}

	#if REGION // caret rects
	@:noCompletion var __caretCache:CaretCache;
	function __getCaretRects():Array<Rectangle> {
		// if the label has changed, update the cache
		if(__caretCache == null || !__caretCache.matches(label)) {
			__caretCache = new CaretCache(label, __buildCaretRects());
		}
		return __caretCache.rects;
	}

	// one rect per caret pos (including empty lines)
	function __buildCaretRects():Array<Rectangle> {
		final text = label.text;
		final metrics = text.length > 0 ? label.textField.getLineMetrics(0) : null;
		final lineHeight:Float = metrics != null ? metrics.height : label.size + 4;

		final rects = new Array<Rectangle>(); // oopsie

		var cx = 2.0, cy = 2.0;

		for(i in 0...text.length+1) {
			if(i < text.length && !__isNewline(text.charAt(i)) && __getCharacterRect(i)) {
				cx = cacheRect.x;
				cy = cacheRect.y;
			} else if (i > 0) if(__isNewline(text.charAt(i-1))) {
				//start of empty line
				cx = 2; // the funi 2 offset
				cy += lineHeight;
			} else if (__getCharacterRect(i -1)) {
				// the end of theline
				cx = cacheRect.right;
				cy = cacheRect.y;
			}
			rects.push(new Rectangle(cx, cy, 0, lineHeight));
		}

		return rects;
	}
	#end

	// tHe closest caret position to the given point (relative to label)
	function __getIndexAtPoint(point:FlxPoint):Int {
		var closestIndex = 0;
		var closestDistX = Math.POSITIVE_INFINITY, closestDistY = Math.POSITIVE_INFINITY;

		for(i => rect in __getCaretRects()) {
			// THIS TOOK ME LIKE 2 FREAKIN' HOURS
			final dy = Math.max(0, Math.max(rect.y - point.y, point.y - rect.bottom));
			final dx = Math.abs(point.x - rect.x);

			if(dy < closestDistY || (dy == closestDistY && dx < closestDistX)) {
				closestIndex = i;
				closestDistX = dx;
				closestDistY = dy;
			}
		}

		return closestIndex;
	}

	function __getIndexAtMouse():Int {
		final cam = __lastDrawCameras[0];
		
		final pos = FlxG.mouse.getViewPosition(cam, FlxPoint.get());
		pos.x += cam.scroll.x * scrollFactor.x - label.x;
		pos.y += cam.scroll.y * scrollFactor.y - label.y;

		final index = __getIndexAtPoint(pos);
		pos.put();
		return index;
	}

	function __getIndexOnLine(direction:Int):Int {
		final rects = __getCaretRects();
		final rect = rects[Std.int(CoolUtil.bound(position, 0, label.text.length))];
		
		#if REGION // UP on anywhere on the first line puts you at the start
		if(direction < 0 && rect.y <= rects[0].y) {
			return 0;// start
		}
		#end

		#if REGION // DOWN anywhere on the final lind puts you at the end.
		if(direction > 0 && rect.y >= rects[rects.length - 1].y) {
			return label.text.length; // end
		}
		#end
		
		final point = FlxPoint.get(rect.x, rect.y + rect.height * (.5 + direction));
		final index = __getIndexAtPoint(point);
		point.put();
		return index;
	}
	#end

	#if REGION // Selection stuff
	function makeSelectionSprite():UISliceSprite {
		// stolen from charting state
		final spr = new UISliceSprite (0, 0, 2,2, 'editors/ui/selection');
		spr.visible = false;
		spr.incorporeal = true;
		return spr;
	}

	function __updateSelectionSprite() {
		final lines:Array<Rectangle> = [];
		if((focused || __dragging) && hasSelection()) {
			for(i in __selectionStart()...__selectionEnd()) {
				if(!__getCharacterRect(i)) continue;

				final last = lines[lines.length - 1];
				if(last != null && Math.abs(last.y - cacheRect.y) < 1) {
					last.width = cacheRect.right - last.x;
				} else {
					lines.push(cacheRect.clone());
				}
			}
		}

		while(__selectionSprs.length < lines.length) {
			final spr = makeSelectionSprite();
			members.insert(members.indexOf(caretSpr), spr);
			__selectionSprs.push(spr);
		}

		for(i => spr in __selectionSprs) {
			spr.visible = i < lines.length;
			if(!spr.visible) continue;

			final line = lines[i];

			spr.bWidth = Std.int(line.width);
			spr.bHeight = Std.int(line.height);
			spr.alpha = .45;
			spr.follow(this, label.x - x + line.x, label.y - y + line.y);
		}
	}

	function hasSelection():Bool return __anchor >= 0 && __selectionStart() < __selectionEnd();
	inline function __selectionStart():Int return FlxMath.maxInt(0, FlxMath.minInt(__anchor, position));
	inline function __selectionEnd():Int return FlxMath.minInt(label.text.length, FlxMath.maxInt(__anchor, position));

	// As the name suggests, this selects everything, lol
	function selectAll() {
		__anchor = 0;
		position = label.text.length;
		__lastPosition = position;
	}

	function __getLineSide(end:Bool) {
		final rects = __getCaretRects();
		final step = end ? 1 : -1;
		var i = Std.int(CoolUtil.bound(position, 0, label.text.length));
		final lineY = rects[i].y;

		while(i + step >= 0 && i + step < rects.length && Math.abs(rects[i + step].y - lineY) < 1) {
			i += step;
		}

		return i;
	}

	// Moves the caret, holding shift selects any characters/spaces along the way
	function __moveCaret(target:Int, select:Bool) {
		if (!select) __anchor = -1;
		else if (__anchor < 0) __anchor = position;

		position = Std.int(CoolUtil.bound(target, 0, label.text.length));
	}

	function __deleteSelectedText():Bool {
		if (!hasSelection()) {
			__anchor = -1;
			return false;
		}

		__recordChange(); // remember the selection
		final start = __selectionStart();
		label.text = label.text.substr(0, start) + label.text.substr(__selectionEnd());
		position = start;
		__anchor = -1;
		return true;
	}
	#end

	private static var seperators:Array<String> = [
		" ", "\n", "\t", "\r", "-", "_", "=", "+", "/", "\\", "|", ",", ".", ";", ":", "!", "?", "@", "#", "$", "%", "^", "&", "*", "(", ")", "[", "]", "{",
		"}", '"', "'", "<", ">"
	];

	public inline static function isSeperator(char:String):Bool
		return seperators.contains(char);

	public inline static function findWholeWord(text:String, pos:Int, ?isDelete:Bool = false):Null<Array<Int>> {
		if (text.length == 0)
			return null;

		var start = pos;
		var end = pos;

		while (!isDelete && start > 0 && !isSeperator(text.charAt(start - 1)))
			start--;

		while (end < text.length && !isSeperator(text.charAt(end)))
			end++;

		if (end == pos && isSeperator(text.charAt(end - 1)))
			start--;

		return [start, end];
	}

	public function onKeyDown(e:KeyCode, modifier:KeyModifier) {
		// icl im too lazy for all this
		switch e {
			case LEFT | RIGHT | UP | DOWN | HOME | END | BACKSPACE | DELETE | A | Z | Y | V |X: __stampCaretActivity();
			default:
		}

		switch e {
			case RETURN:
				if(multiline && modifier.shiftKey) {
					onTextInput('\n');
					return;
				}

				focused = false;
			case A:
				if (!modifier.ctrlKey || modifier.altKey) {
					UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTTYPE_SOUND);
					return;
				}

				selectAll();
			case Z | Y if(modifier.ctrlKey):
				__recordChange();
				final undo = (e == Z) && !modifier.shiftKey;
				final change:TextChange = undo ? changeHistory.undo() : changeHistory.redo();

				if(change != null) {
					label.text = __textBefore = undo ? change.textBefore : change.textAfter;
					
					var caret = undo ? change.caretBefore : change.caretAfter;
					var anchor = undo ? change.anchorBefore : -1;

					if(anchor >= 0 && Math.abs(anchor - caret) == 1) {
						caret = Std.int(Math.max(anchor, caret));
						anchor = -1;
					}

					position = __caretBefore = Std.int(CoolUtil.bound(caret, 0, label.text.length));
					__anchor = __anchorBefore = anchor;
					__lastDelta = 0;
				}
			case LEFT:
				if (hasSelection() && !modifier.shiftKey) {
					__moveCaret(__selectionStart(), false);
					return;
				}

				var target = position - 1;
				if (modifier.ctrlKey && position > 0) {
					var wordBounds = findWholeWord(label.text, position);
					if (wordBounds != null)
						target = position == wordBounds[0] ? wordBounds[0] - 1 : wordBounds[0];
					else
						target = 0;
				}
				__moveCaret(target, modifier.shiftKey);
			case RIGHT:
				if (hasSelection() && !modifier.shiftKey) {
					__moveCaret(__selectionEnd(), false);
					return;
				}

				var target = position + 1;
				if (modifier.ctrlKey && position < label.text.length) {
					var wordBounds = findWholeWord(label.text, position);
					if (wordBounds != null)
						target = position == wordBounds[1] ? wordBounds[1] + 1 : wordBounds[1];
					else
						target = label.text.length;
				}
				__moveCaret(target, modifier.shiftKey);
			case UP:
				if (multiline)
					__moveCaret(__getIndexOnLine(-1), modifier.shiftKey);
			case DOWN:
				if (multiline)
					__moveCaret(__getIndexOnLine(1), modifier.shiftKey);
			case BACKSPACE:
				UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTREMOVE_SOUND);

				if (__deleteSelectedText()) return;

				if (modifier.ctrlKey) {
					var wordBounds = findWholeWord(label.text, position);
					if (wordBounds != null) {
						label.text = label.text.substr(0, wordBounds[0]) + label.text.substr(wordBounds[1]);
						position = wordBounds[0];
					}
					return;
				}

				if (position > 0) {
					label.text = label.text.substr(0, position - 1) + label.text.substr(position);
					changeSelection(-1);
				}
			case DELETE:
				UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTREMOVE_SOUND);

				if (__deleteSelectedText()) return;

				if (modifier.ctrlKey) {
					var wordBounds = findWholeWord(label.text, position, true);
					if (wordBounds != null) {
						label.text = label.text.substr(0, wordBounds[0]) + label.text.substr(wordBounds[1]);
						position = wordBounds[0];
					}
					return;
				}

				if (position < label.text.length) {
					label.text = label.text.substr(0, position) + label.text.substr(position + 1);
				}
			case HOME:
				__moveCaret(multiline && !modifier.ctrlKey ? __getLineSide(false) : 0, modifier.shiftKey);
			case END:
				__moveCaret(multiline && !modifier.ctrlKey ? __getLineSide(true) : label.text.length, modifier.shiftKey);
			case V:
				// Hey lj here, fixed copying because before we checked if the modifier was left or right ctrl
				// but somehow it gave a int outside of the KeyModifier's range :sob:
				// apparently there is a boolean that just checks for you. yw :D

				// if we are not holding ctrl, ignore
				if (!modifier.ctrlKey) {
					UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTTYPE_SOUND);
					return;
				}

				UIState.playEditorSound(Flags.DEFAULT_EDITOR_PASTE_SOUND);

				// we pasting
				var data:String = Clipboard.generalClipboard.getData(TEXT_FORMAT);
				if (data != null)
					onTextInput(data);
			case C:
				// if we are not holding ctrl, ignore
				if (!modifier.ctrlKey) {
					UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTTYPE_SOUND);
					return;
				}

				UIState.playEditorSound(Flags.DEFAULT_EDITOR_COPY_SOUND);

				// copying
				Clipboard.generalClipboard.setData(TEXT_FORMAT, hasSelection() ? label.text.substring(__selectionStart(), __selectionEnd()) : label.text);
			case X:
				// if we are not holding ctrl, ignore
				if (!modifier.ctrlKey) {
					UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTTYPE_SOUND);
					return;
				}

				UIState.playEditorSound(Flags.DEFAULT_EDITOR_CUT_SOUND);

				// cutting
				if (!hasSelection()) selectAll();
				Clipboard.generalClipboard.setData(TEXT_FORMAT, label.text.substring(__selectionStart(), __selectionEnd()));
				__deleteSelectedText();
			default:
				if (modifier.ctrlKey || modifier.altKey || modifier.shiftKey)
					return;

				UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTTYPE_SOUND);
		}
	}

	public function changeSelection(change:Int) {
		position = Std.int(CoolUtil.bound(position + change, 0, label.text.length));
	}

	public function onKeyUp(e:KeyCode, modifier:KeyModifier) {}

	public function onTextInput(text:String):Void {
		// windows pastes \r\n for some freakin' reason
		text = StringTools.replace(text, "\r\n", "\n"); // regex instead?
		text = StringTools.replace(text, "\r", "\n");

		// non-multiline boxes cannot have newlines
		if(!multiline) text = StringTools.replace(text, "\n", ' ');

		__deleteSelectedText();
		label.text = label.text.substr(0, position) + text + label.text.substr(position);
		position += text.length;
	}

	// untested, but this should be a fix for if the text wont type
	public function onTextEdit(text:String, start:Int, end:Int):Void {
		if (text.length > 0) __deleteSelectedText();
		label.text = label.text.substr(0, position) + text + label.text.substr(position);
		position += text.length;
	}
}

@:publicFields @:structInit
final class TextChange {
	var textBefore:String;
	var textAfter:String;
	var caretBefore:Int;
	var anchorBefore:Int;
	var caretAfter:Int;
}

//@:publicFields @:structInit
final class CaretCache {
	public final rects:Array<Rectangle>;

	final text:String;
	final size:Int;
	final width:Float;
	final font:String;

	public function new(label:UIText, rects:Array<Rectangle>) {
		this.rects = rects;
		text = label.text;
		size = label.size;
		width = label.fieldWidth;
		font = label.font;
	}

	public inline function matches(label:UIText):Bool {
		return text == label.text 
			&& size == label.size
			&& width == label.fieldWidth
			&& font == label.font;
	}
}
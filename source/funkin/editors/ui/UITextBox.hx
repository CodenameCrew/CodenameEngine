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
				this.recordChange();

				final isCaretActive = __dragging || (FlxG.game.ticks - __lastCaretActivityMs) < CARET_ACTIVE_MS;
				caretSpr.alpha = (!hasSelection && (isCaretActive || (FlxG.game.ticks % 666) >= 333)) ? 1 : 0; // so fast

				final caretRect = getCaretRects()[Std.int(CoolUtil.bound(position, 0, label.text.length))];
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

		if(scrollBar != null) updateScroller(overBar, wasHovered);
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

	function updateScroller(overBar:Bool, hovered:Bool) {
		inline function __withinView(top:Float,height:Float):Bool {
			return top >= y + PADDING - 2 && top + height <= y + bHeight - PADDING + 2;
		}

		final rects = getCaretRects();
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

	@:noCompletion function recordChange() {
		final anchor = hasSelection ? __anchor : -1;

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
				&& !(delta == 1 && label.text.charCodeAt(position - 1) == " ".code))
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
	@:noCompletion var __cacheRect:Rectangle = new Rectangle();

	// updates `__cacheRect` with the bounds of the character at
	// `index`, and returns if anything changes.
	@:noCompletion function __getCharacterRect(index:Int):Bool {
		__cacheRect.setEmpty();
		@:privateAccess label.textField.__getCharBoundaries(index, __cacheRect);
		return __cacheRect.height > 0;
	}

	#if REGION // caret rects
	@:noCompletion var __caretCache:CaretCache;
	function getCaretRects():Array<Rectangle> {
		// if the label has changed, update the cache
		if(__caretCache == null || !__caretCache.matches(label)) {
			__caretCache = new CaretCache(label, __buildCaretRects());
		}
		return __caretCache.rects;
	}

	// one rect per caret pos (including empty lines)
	@:noCompletion function __buildCaretRects():Array<Rectangle> {
		final text = label.text;
		final metrics = text.length > 0 ? label.textField.getLineMetrics(0) : null;
		final lineHeight:Float = metrics != null ? metrics.height : label.size + 4;

		final rects = new Array<Rectangle>(); // oopsie

		var cx = 2.0, cy = 2.0;

		for(i in 0...text.length+1) {
			if(i < text.length && text.charCodeAt(i) != '\n'.code && __getCharacterRect(i)) {
				cx = __cacheRect.x;
				cy = __cacheRect.y;
			} else if (i > 0) if(text.charCodeAt(i-1) == '\n'.code) {
				//start of empty line
				cx = 2; // the funi 2 offset
				cy += lineHeight;
			} else if (__getCharacterRect(i -1)) {
				// the end of theline
				cx = __cacheRect.right;
				cy = __cacheRect.y;
			}
			rects.push(new Rectangle(cx, cy, 0, lineHeight));
		}

		return rects;
	}
	#end

	// The closest caret position to the given point (relative to the label).
	@:noCompletion function __getIndexAtPoint(point:FlxPoint):Int {
		var closestIndex = 0;
		var closestDistX = Math.POSITIVE_INFINITY, closestDistY = Math.POSITIVE_INFINITY;

		for(i => rect in getCaretRects()) {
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

	@:noCompletion function __getIndexAtMouse():Int {
		final cam = __lastDrawCameras[0];

		final pos = FlxG.mouse.getViewPosition(cam, FlxPoint.get());
		pos.x += cam.scroll.x * scrollFactor.x - label.x;
		pos.y += cam.scroll.y * scrollFactor.y - label.y;

		final index = __getIndexAtPoint(pos);
		pos.put();
		return index;
	}

	@:noCompletion function __getIndexOnLine(direction:Int):Int {
		final rects = getCaretRects();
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

	@:noCompletion function __updateSelectionSprite() {
		final lines:Array<Rectangle> = [];
		if((focused || __dragging) && hasSelection) {
			for(i in __selectionStart()...__selectionEnd()) {
				if(!__getCharacterRect(i)) continue;

				final last = lines[lines.length - 1];
				if(last != null && Math.abs(last.y - __cacheRect.y) < 1) {
					last.width = __cacheRect.right - last.x;
				} else {
					lines.push(__cacheRect.clone());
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

	public var hasSelection(get, never):Bool;
	@:noCompletion function get_hasSelection():Bool return __anchor >= 0 && __selectionStart() < __selectionEnd();
	
	@:noCompletion inline function __selectionStart():Int return FlxMath.maxInt(0, FlxMath.minInt(__anchor, position));
	@:noCompletion inline function __selectionEnd():Int return FlxMath.minInt(label.text.length, FlxMath.maxInt(__anchor, position));

	// As the name suggests, this selects everything, lol
	public function selectAll() {
		__anchor = 0;
		position = label.text.length;
		__lastPosition = position;
	}

	@:noCompletion function __getLineSide(end:Bool) {
		final rects = getCaretRects();
		final step = end ? 1 : -1;
		var i = Std.int(CoolUtil.bound(position, 0, label.text.length));
		final lineY = rects[i].y;

		while(i + step >= 0 && i + step < rects.length && Math.abs(rects[i + step].y - lineY) < 1) {
			i += step;
		}

		return i;
	}

	// Moves the caret, holding shift selects any characters/spaces along the way
	@:noCompletion function __moveCaret(target:Int, select:Bool) {
		if (!select) __anchor = -1;
		else if (__anchor < 0) __anchor = position;

		position = Std.int(CoolUtil.bound(target, 0, label.text.length));
	}

	@:noCompletion function __deleteSelectedText():Bool {
		if (!hasSelection) {
			__anchor = -1;
			return false;
		}

		this.recordChange(); // remember the selection
		final start = __selectionStart();
		label.text = label.text.substr(0, start) + label.text.substr(__selectionEnd());
		position = start;
		__anchor = -1;
		return true;
	}
	#end

	private static var separators:Array<String> = [
		" ", "\n", "\t", "\r", "-", "_", "=", "+", "/", "\\", "|", ",", ".", ";", ":", "!", "?", "@", "#", "$", "%", "^", "&", "*", "(", ")", "[", "]", "{",
		"}", '"', "'", "<", ">"
	];

	@:noCompletion function __findWordEdge(from:Int, step:Int, ?separateNewlines:Bool = false):Int {
		final text = label.text;
		var i = Std.int(CoolUtil.bound(from, 0, text.length));

		if (step < 0 && i <= 0) return 0;

		final first:Int = text.charCodeAt(step < 0 ? i - 1 : i);

		// Treats newlines as their own type of, y'know, thingy 
		if (separateNewlines && first == "\n".code) return i + step;

		// Whether we've left the starting word/seperator
		var passedFirst = false;
		
		final startingSep = separators.contains(String.fromCharCode(first));
		while (step < 0 ? i > 0 : i < text.length) {
			final char:Int = text.charCodeAt(step < 0 ? i - 1 : i);

			if (char == "\n".code) {
				if (step > 0 && i == from && !separateNewlines) i++;
				break;
			}

			final sep:Bool = separators.contains(String.fromCharCode(char));

			if (sep != startingSep) passedFirst = true;
			else if (passedFirst) break;

			i += step;
		}

		return i;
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

			#if REGION // shortcut handling
			case A | C | V | X | Z | Y:
				if (!(modifier.ctrlKey && !modifier.altKey)) {
					UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTTYPE_SOUND);
					return;
				}

				switch e {
					case A: selectAll();
					case Z | Y:
						this.recordChange();
						final undo = (e == Z) && !modifier.shiftKey;
						final change:TextChange = undo ? changeHistory.undo() : changeHistory.redo();

						if (change != null) {
							label.text = __textBefore = undo ? change.textBefore : change.textAfter;

							var caret = undo ? change.caretBefore : change.caretAfter;
							var anchor = undo ? change.anchorBefore : -1;

							if (anchor >= 0 && Math.abs(anchor - caret) == 1) {
								caret = Std.int(Math.max(anchor, caret));
								anchor = -1;
							}

							position = __caretBefore = Std.int(CoolUtil.bound(caret, 0, label.text.length));
							__anchor = __anchorBefore = anchor;
							__lastDelta = 0;
						}
					case V:
						// Hey lj here, fixed copying because before we checked if the modifier was left or right ctrl
						// but somehow it gave a int outside of the KeyModifier's range :sob:
						// apparently there is a boolean that just checks for you. yw :D

						UIState.playEditorSound(Flags.DEFAULT_EDITOR_PASTE_SOUND);

						// we pasting
						final data:String = Clipboard.generalClipboard.getData(TEXT_FORMAT);
						if (data != null) onTextInput(data);
					case C:
						UIState.playEditorSound(Flags.DEFAULT_EDITOR_COPY_SOUND);

						// copying
						Clipboard.generalClipboard.setData(TEXT_FORMAT, hasSelection ? label.text.substring(__selectionStart(), __selectionEnd()) : label.text);
					case X:
						UIState.playEditorSound(Flags.DEFAULT_EDITOR_CUT_SOUND);

						// cutting
						if (!hasSelection) selectAll();
						Clipboard.generalClipboard.setData(TEXT_FORMAT, label.text.substring(__selectionStart(), __selectionEnd()));
						__deleteSelectedText();
					default:
				}
			#end

			#if REGION // caret movement
			// todo: shorten this somehow
			case LEFT:
				if (hasSelection && !modifier.shiftKey) {
					__moveCaret(__selectionStart(), false);
					return;
				}

				final target = modifier.ctrlKey ? __findWordEdge(position, -1) : position - 1;
				__moveCaret(target, modifier.shiftKey);
			case RIGHT:
				if (hasSelection && !modifier.shiftKey) {
					__moveCaret(__selectionEnd(), false);
					return;
				}

				final target = modifier.ctrlKey ? __findWordEdge(position, 1) : position + 1;
				__moveCaret(target, modifier.shiftKey);
			case UP | DOWN: if (multiline) __moveCaret(__getIndexOnLine(e == UP ? -1 : 1), modifier.shiftKey);
			#end

			case BACKSPACE:
				UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTREMOVE_SOUND);

				if (__deleteSelectedText()) return;

				#if REGION // Delete the word on the left of caret.
				if (modifier.ctrlKey) {
					final start = __findWordEdge(position, -1, true);
					if(start < position) {
						this.recordChange();
						label.text = label.text.substr(0, start) + label.text.substr(position);
						position = start;
					}
					return;
				}
				#end

				if (position > 0) {
					label.text = label.text.substr(0, position - 1) + label.text.substr(position);
					changeSelection(-1);
				}
			case DELETE:
				UIState.playEditorSound(Flags.DEFAULT_EDITOR_TEXTREMOVE_SOUND);

				if (__deleteSelectedText()) return;

				#if REGION // Delete the word on the right of caret.
				if (modifier.ctrlKey) {
					final end = __findWordEdge(position, 1);
					if(end > position) {
						this.recordChange();
						label.text = label.text.substring(0, position) + label.text.substring(end);
					}
					return;
				}
				#end

				if (position < label.text.length) {
					label.text = label.text.substr(0, position) + label.text.substr(position + 1);
				}
			case HOME: __moveCaret(multiline && !modifier.ctrlKey ? __getLineSide(false) : 0, modifier.shiftKey);
			case END: __moveCaret(multiline && !modifier.ctrlKey ? __getLineSide(true) : label.text.length, modifier.shiftKey);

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
		// caret can still blink while typing
		__stampCaretActivity();

		// windows pastes \r\n for some freakin' reason
		text = StringTools.replace(text, "\r\n", "\n");
		text = StringTools.replace(text, "\r", "\n");

		// non-multiline boxes cannot have newlines
		if(!multiline) text = StringTools.replace(text, "\n", ' ');

		__deleteSelectedText();
		label.text = label.text.substr(0, position) + text + label.text.substr(position);
		position += text.length;
	}

	public function onTextEdit(text:String, start:Int, end:Int):Void {}
}

@:publicFields @:structInit
final class TextChange {
	var textBefore:String;
	var textAfter:String;
	var caretBefore:Int;
	var anchorBefore:Int;
	var caretAfter:Int;
}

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
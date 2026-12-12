package funkin.editors.charter;

import funkin.editors.ui.UIContextMenu.UIContextMenuOption;
import flixel.util.FlxColor;
import flixel.group.FlxSpriteGroup;
import flixel.sound.FlxSound;
import flixel.sound.FlxSoundData;
import funkin.backend.chart.ChartData.ChartStrumLine;
import funkin.backend.shaders.CustomShader;
import funkin.editors.ui.UITopMenu.UITopMenuButton;
import funkin.game.Character;
import funkin.game.HealthIcon;
import funkin.editors.charter.Charter.CharacterChange;

class CharterStrumline extends UISprite {
	public var strumLine:ChartStrumLine;

	public var draggingSprite:UISprite;
	public var healthIcons:FlxSpriteGroup;
	public var button:CharterStrumlineOptions;
	public var highlightColor:FlxColor;

	public var draggable:Bool = false;
	public var dragging:Bool = false;

	public var curMenu:UIContextMenu = null;

	public var characterChanges:Array<CharacterChange> = [];

	public var vocals:FlxSound;
	public var hasVocals:Bool = false;
	public var vocalsVolume:Float = 1;
	public var hitsoundVolume:Float = 1;

	public var keyCount:Int = 4;
	public var startingID(get, null):Int;
	private var __startingID:Int = -1;
	public function get_startingID():Int {
		if (__startingID != -1) return __startingID;

		var index = Charter.instance.strumLines.members.indexOf(this);
		if (index < 1) return __startingID = 0; //-1 or 0

		var v:Int = 0;
		for (i in 0...index) v += Charter.instance.strumLines.members[i].keyCount;
		return __startingID = v;
	}

	public var selectedWaveform(default, set):Int = -1;
	public function set_selectedWaveform(value:Int):Int {
		if (value == -1) waveformShader = null;
		else {
			var shaderName:String = Charter.waveformHandler.waveformList[value];
			waveformShader = Charter.waveformHandler.waveShaders.get(shaderName);
		}
		return selectedWaveform = value;
	}
	public var waveformShader:CustomShader;

	public function new(strumLine:ChartStrumLine) {
		super();
		this.strumLine = strumLine;

		scrollFactor.set(1, 0);
		alpha = 0;

		if(strumLine.visible == null) strumLine.visible = true;

		keyCount = strumLine.keyCount != null ? strumLine.keyCount : 4;

		changedCharacters = strumLine.characters != null ? strumLine.characters : [];

		healthIcons = new FlxSpriteGroup(x, y);

		regenerateIcons(changedCharacters);

		members.push(healthIcons);

		draggingSprite = new UISprite();
		draggingSprite.loadGraphic(Paths.image("editors/charter/strumline-drag"));
		draggingSprite.alpha = 0.4;
		draggingSprite.y = 9;
		draggingSprite.antialiasing = true;
		draggingSprite.cursor = CLICK;
		members.push(draggingSprite);

		button = new CharterStrumlineOptions(this);
		members.push(button);

		updateInfo();

		selectedWaveform = -1;
	}

	public function regenerateIcons(icons:Array<String>) {
		if (healthIcons.length > 0) healthIcons.clear();

		var maxCol = icons.length < 4 ? icons.length : 4;
		var maxRow = Math.floor((icons.length - 1) / 4) + 1;
		for (i => icon in icons) {
			var healthIcon = new HealthIcon(Character.getIconFromCharName(icon));
			healthIcon.scale.x = healthIcon.scale.y = Math.max((0.6 - (icons.length / 20)), 0.35) * (150 / Math.max(healthIcon.frameWidth, healthIcon.frameHeight));
			healthIcon.updateHitbox();
			healthIcon.x = FlxMath.lerp(0, Math.min(icons.length * 20, 120), (maxCol-1 != 0 ? (i % 4) / (maxCol-1) : 0));
			healthIcon.y = (draggable ? 14 : 7) + FlxMath.lerp(0, Math.min(maxRow * 15, 60), (maxRow-1 != 0 ? Math.floor(i / 4) / (maxRow-1) : 0));
			healthIcon.alpha = strumLine.visible ? 1 : 0.4;
			healthIcons.add(healthIcon);
		}

		updateHighlightColor(icons);
	}

	private var __healthYOffset:Float = 0;
	private var __draggingYOffset:Float = 0;
	var changedCharacters:Array<String> = [];

	public override function update(elapsed:Float) {
		if (FlxG.keys.justPressed.K) draggable = !draggable;

		healthIcons.follow(this, ((40 * keyCount) - healthIcons.width) / 2, 7 + (__healthYOffset = FlxMath.lerp(__healthYOffset, draggable ? 8 : 0, 1/20)));

		draggingSprite.selectable = draggable;
		if (draggable) {
			draggingSprite.updateSpriteRect();

			var fullAlpha:Float = UIState.state.isOverlapping(draggingSprite, @:privateAccess draggingSprite.__rect) || dragging ? 0.9 : 0.35;
			draggingSprite.alpha = FlxMath.lerp(draggingSprite.alpha, fullAlpha, 1 / 12);
		} else {
			draggingSprite.alpha = FlxMath.lerp(draggingSprite.alpha, 0, 1 / 12);
		}
		var dragScale:Float = FlxMath.lerp(draggingSprite.scale.x, draggable ? 1 : 0.8, 1 / 16);
		draggingSprite.scale.set(dragScale, dragScale);
		draggingSprite.updateHitbox();
		draggingSprite.follow(this, ((keyCount*40)/2) - (draggingSprite.width/2), 6 + (__draggingYOffset = FlxMath.lerp(__draggingYOffset, draggable ? 3 : 0, 1/12)));
		button.follow(this, 0, 95);

		var characters = getIconsFromStep(Charter.instance.curStepFloat);
		if(characters.join(",") != changedCharacters.join(",")) //comparing arrays wasnt working
			regenerateIcons(characters);

		changedCharacters = characters;

		super.update(elapsed);
	}

	public function getIconsFromStep(s:Float):Array<String> {
		var characters:Array<String> = strumLine.characters != null ? strumLine.characters.copy() : [];
		for(change in characterChanges)
			if(change.step <= s)
				characters[change.index] = change.character;

		return characters;
	}

	static var __stupidScriptParamArray:Array<Dynamic> = [];
	public function updateInfo() {
		keyCount = strumLine.keyCount != null ? strumLine.keyCount : 4;

		var asset = strumLine.vocalsSuffix.length > 0 ? FlxSoundData.fromAssetKey(Paths.voices(PlayState.SONG.meta.name, PlayState.difficulty, strumLine.vocalsSuffix), false) : null;
		if (asset != null && asset.isStreamable) asset.buffer.load();

		if (vocals == null) {
			vocals = FlxG.sound.list.recycle(FlxSound);
			vocals.alive = vocals.exists = true;
		}
		if (asset != null) {
			asset.volume = PlayState.SONG.meta.volume;
			vocals.reset();
			vocals.loadEmbedded(asset);
			hasVocals = true;
		}
		else {
			vocals.destroy();
			hasVocals = false;
		}
		vocals.group = FlxG.sound.defaultMusicGroup;

		updateHighlightColor();

		if (Charter.instance != null) {
			__stupidScriptParamArray[0] = this;
			__stupidScriptParamArray[1] = strumLine;
			Charter.instance.stateScripts.call('onStrumlineUpdateInfo', __stupidScriptParamArray);
		}
	}

	function updateHighlightColor(?icons:Array<String>){
		if(icons == null) icons = changedCharacters;

		highlightColor = 0xFFFFFFFF;
		if (icons[0] != null) {
			var characterXML = Character.getXMLFromCharName(icons[0]);
			if (characterXML != null && characterXML.x.exists("color")) highlightColor = FlxColor.fromString(characterXML.x.get("color"));

			//make darker colors more visible for the highlight
			highlightColor.brightness = Math.max(highlightColor.brightness, 0.65);
		}
	}
}

class CharterStrumlineOptions extends UITopMenuButton {
	var strLine:CharterStrumline;
	public function new(parent:CharterStrumline) {
		// TODO: better id for this
		super(0, 95, null, TU.translate("charter.strumLine.button-name"), []);
		strLine = parent;
	}

	public override function update(elapsed:Float) {
		super.update(elapsed);
		alpha = FlxMath.lerp(1/20, 1, alpha); // so that instead of 0% it is 33% visible
		bWidth = 40 * strLine.keyCount;
		this.label.fieldWidth = bWidth;
	}

	public override function openContextMenu() {
		contextMenu = [
			{
				label: TU.translate("charter.strumLine.hitsounds"),
				slider: {
					min: 0,
					max: 1,
					value: strLine.hitsoundVolume,
					onChange: function(t) {
						strLine.hitsoundVolume = t.slider.value;
						t.icon = t.slider.value > 0.5 ? 7 : (t.slider.value > 0 ? 8 : 9);
					}
				},
				onIconClick: Charter.instance._slider_mutetoggle,
				icon: 7
			},
			null,
			{
				label: TU.translate("charter.strumLine.edit"),
				onSelect: function (_) {
					Charter.instance.editStrumline(strLine.strumLine);
				},
				color: 0xFF959829,
				icon: 4
			},
			{
				label: TU.translate("charter.strumLine.delete"),
				onSelect: function (_) {
					Charter.instance.deleteStrumlineFromData(strLine.strumLine);
				},
				color: 0xFF982929,
				icon: 3
			}
		];

		if (strLine.hasVocals) {
			contextMenu.insert(1, {
				label: TU.translate("charter.strumLine.vocals"),
				slider: {
					min: 0,
					max: 1,
					value: strLine.vocalsVolume,
					onChange: function(t) {
						strLine.vocalsVolume = t.slider.value;
						strLine.vocals.volume = Charter.instance.vocals.volume * strLine.vocalsVolume;
						t.icon = t.slider.value > 0.5 ? 7 : (t.slider.value > 0 ? 8 : 9);
					}
				},
				onIconClick: Charter.instance._slider_mutetoggle,
				icon: 7
			});
		}

		var waveformOptions:Array<UIContextMenuOption> = [
			{
				label: TU.translate("charter.strumLine.noWaveform"),
				onSelect: function(_) {strLine.selectedWaveform = -1;},
				icon: strLine.selectedWaveform == -1 ? 1 : 0
			}
		];

		for (i => name in Charter.waveformHandler.waveformList)
			waveformOptions.push({
				label: name,
				onSelect: function(_) {strLine.selectedWaveform = i;},
				icon: strLine.selectedWaveform == i ? 6 : 5
			});

		contextMenu.insert(0, {
			label: TU.translate("charter.strumLine.waveforms"),
			childs: waveformOptions
		});
		contextMenu.insert(1, null);

		var cam = Charter.instance.charterCamera;
		var point = CoolUtil.worldToScreenPosition(this, cam);
		curMenu = UIState.state.openContextMenu(contextMenu, null, point.x, point.y + (bHeight*cam.zoom), Std.int(bWidth * cam.zoom));
		point.put();
	}
}
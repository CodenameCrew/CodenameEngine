package funkin.options.categories;

import funkin.savedata.FunkinSave;
#if UPDATE_CHECKING
import funkin.backend.system.updating.UpdateAvailableScreen;
import funkin.backend.system.updating.UpdateUtil;
#end

class MiscOptions extends TreeMenuScreen {
	var checkForUpdates:TextOption;
	public function new() {
		super('optionsTree.miscellaneous-name', 'optionsTree.miscellaneous-desc', 'MiscOptions.');

		add(new Checkbox(getNameID('devMode'), getDescID('devMode'), 'devMode'));
		add(new Checkbox(getNameID('allowConfigWarning'), getDescID('allowConfigWarning'), 'allowConfigWarning'));
		#if UPDATE_CHECKING
		if (!UpdateUtil.disabled) {
			add(new Checkbox(getNameID('allowUpdates'), getDescID('allowUpdates'), 'allowUpdates'));
			add(new Checkbox(getNameID('allowReleaseCandidates'), getDescID('allowReleaseCandidates'), 'allowReleaseCandidates'));
			add(checkForUpdates = new TextOption(getNameID('checkForUpdates'), getDescID('checkForUpdates'), () -> {
				checkForUpdates.rawText = getID('checkForUpdates-check');
				var holdingShift:Bool = FlxG.keys.pressed.SHIFT;
				UpdateUtil.check(Options.allowReleaseCandidates, true, (result) -> {
					if (result.needsUpdate || (holdingShift && result.releases.length > 0)) FlxG.switchState(new UpdateAvailableScreen(result));
					else checkForUpdates.rawText = getID('checkForUpdates-noUpdateFound');
				});
			}));
		}
		#end

		add(new Separator());
		add(new TextOption(getNameID('resetSaveData'), getDescID('resetSaveData'), () -> {
			FunkinSave.save.erase();
			FunkinSave.highscores.clear();
			FunkinSave.flush();
		}));
	}
}
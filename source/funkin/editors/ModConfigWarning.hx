package funkin.editors;

import funkin.backend.assets.ModsFolderLibrary;
import flixel.FlxState;
import mini.Ini;

class ModConfigWarning extends UIState {
	public static var hadPopup:Bool = false;

	var library:ModsFolderLibrary = null;
	var goToState:Class<FlxState>;
	var useAPIWarning:Bool = false;

	@:isVar public static var defaultModConfigText(get, null):String;
	@:noCompletion static function get_defaultModConfigText() {
		if(defaultModConfigText == null) defaultModConfigText = Ini.stringify(makeDefaultModConfig(), true);
		return defaultModConfigText;
	}

	public static function makeDefaultModConfig():Ini {
		final ini = new Ini();
		
		final common = ini.addSection("Common"); common.comment(" This section applies the 'MOD_' prefix to the flags so you don\'t have to.", HASHTAG, true);
		common.set("NAME", "YOUR MOD NAME HERE");
		common.set("DESCRIPTION", "YOUR MOD DESCRIPTION HERE");
		common.set("AUTHOR", "YOU/YOUR TEAM HERE");
		common.set("VERSION", "YOUR MOD'S VERSION HERE");
		common.newline();
		common.comment(" This is used to check for version compatibility!");
		common.comment(" By default, the current API version is used.");
		common.comment(" Mods with a lower API version will need to get updated if needed!!!!!!!!!!!!!!");
		common.set("API_VERSION", Flags.CURRENT_API_VERSION);
		common.newline();
		common.set('DOWNLOAD_LINK', "YOUR MOD PAGE LINK HERE");
		common.newline();
		common.comment(" Icons to display as the game window icon. (NOTE: Small icons like 16x16 only shows up in Windows)");
		common.comment("ICONS=images/icon.png,images/icon64.png,images/icon32.png,images/icon16.png", SEMICOLON);
		common.comment("ICONS=icon,icon64,icon32,icon16", SEMICOLON);
		common.newline();
		
		final flags = ini.addSection("Flags"); flags.comment(" This section doesn't apply any prefix.", HASHTAG, true);
		flags.comment(" Set this to false if you want to bring back the warning state (prior to 1.0.0)");
		flags.comment(" NOTE: Beta warning state has been renamed from BetaWarningState.hx to WarningState.hx");
		flags.set("DISABLE_WARNING_SCREEN", true);
		flags.newline();
		flags.comment(" Some people might not translate their mods, but if you do then you may set this to false");
		flags.set("DISABLE_LANGUAGES", true);
		flags.newline();
		
		final discord = ini.addSection("Discord"); discord.comment(" This section applies the 'MOD_DISCORD_' prefix to the flags so you don\'t have to.",HASHTAG, true);
		discord.set("CLIENT_ID", "");
		discord.set("LOGO_KEY", "");
		discord.set("LOGO_TEXT", "");
		discord.newline();
		
		final stateRedirs = ini.addSection("StateRedirects"); stateRedirs.comment(" This section is used for state redirecting, see examples below.", HASHTAG, true);
		stateRedirs.comment('StoryMenuState="funkin.menus.FreeplayState"', SEMICOLON); // uhh
		stateRedirs.comment('FreeplayState="scriptedFreeplayState"', SEMICOLON);
		stateRedirs.newline();

		final redirsForceFlag = ini.addSection("StateRedirects.force");
		redirsForceFlag.comment(' Use this if you want to override redirects set by subsequent addons/mods', HASHTAG, true);
		
		return ini;
	}

	public function new(library:ModsFolderLibrary, ?goToState:Class<FlxState>, ?useAPIWarning:Bool = false) {
		super();
		this.library = library;
		this.goToState = goToState != null ? goToState : funkin.menus.TitleState;
		this.useAPIWarning = useAPIWarning;
	}

	public function goBack() {
		MusicBeatState.skipTransOut = MusicBeatState.skipTransIn = false;
		FlxG.switchState(cast Type.createInstance(goToState, []));
	}

	override function createPost() {
		super.createPost();
		hadPopup = true;

		var substate = useAPIWarning ? new UIWarningSubstate(TU.translate("modApiWarning.warningTitle", [Flags.MOD_API_VERSION != null ? Std.string(Flags.MOD_API_VERSION) : '???', Flags.CURRENT_API_VERSION]), TU.translate("modApiWarning.warningDesc"), [
			{
				label: TU.translate("editor.ok"),
				color: 0x969533,
				onClick: function (_) {
					goBack();
				}
			}
		], false) : new UIWarningSubstate(TU.translate("modConfigWarning.warningTitle"), TU.translate("modConfigWarning.warningDesc"), [
			{
				label: TU.translate("editor.notNow"),
				color: 0x969533,
				onClick: function (_) {
					goBack();
				}
			},
			{
				label: TU.translate("editor.yes"),
				onClick: function(_) {
					var path = '${library.folderPath}/data/config/modpack.ini';
					CoolUtil.safeSaveFile(path, defaultModConfigText);
					openSubState(new UIWarningSubstate(TU.translate("modConfigWarning.createdTitle"), TU.translate("modConfigWarning.createdDesc", [path]), [
						{
							label: TU.translate("editor.ok"),
							onClick: function (_) {
								goBack();
							}
						},
					], false));
				}
			}
		], false);
		openSubState(substate);
	}
}

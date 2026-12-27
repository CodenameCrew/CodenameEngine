import funkin.backend.system.Flags;

var reported = false;

function postUpdate(elapsed) {
	if (reported) return;
	reported = true;

	var passed = Flags.MOD_NAME == "Tune Engine Config Smoke Test"
		&& Flags.MOD_AUTHOR == "Tune Engine QA"
		&& Flags.MOD_API_VERSION == Flags.CURRENT_API_VERSION;

	trace(passed
		? "PASS: Tune Engine modpack metadata loaded."
		: "FAIL: Tune Engine modpack metadata did not match.");
}

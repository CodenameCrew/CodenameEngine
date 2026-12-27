var updateReported = false;
var stateSwitchReported = false;

function postUpdate(elapsed) {
	if (updateReported) return;
	updateReported = true;
	trace("PASS: Tune Engine global script received postUpdate.");
}

function postStateSwitch() {
	if (stateSwitchReported) return;
	stateSwitchReported = true;
	trace("PASS: Tune Engine global script received postStateSwitch.");
}

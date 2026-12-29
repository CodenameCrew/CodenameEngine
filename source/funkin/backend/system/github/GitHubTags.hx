package funkin.backend.system.github;

typedef GitHubTags = {
	var name:String;
	var zipball_url:String;
	var tarball_url:String;
	var commit:TagCommitData;
	var node_id:String;
}

typedef TagCommitData = {
	/**
	 * Commit Hash (Long)
	 */
	var sha:String;
	var url:String;
}
#!/usr/bin/env sh
set -eu

root=$(CDPATH= cd "$(dirname "$0")" && pwd)
output="$root/packages"
mkdir -p "$output"

build_package() {
	source=$1
	archive=$2
	rm -f "$output/$archive.zip"
	(cd "$root/$source" && zip -q -r "$output/$archive.zip" data)
}

build_package config-smoke TuneEngineConfigSmoke
build_package global-script-smoke TuneEngineGlobalScriptSmoke
printf 'Built softcoded smoke-test mods in %s\n' "$output"

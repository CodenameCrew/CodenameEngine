#!/usr/bin/env bash

if ! command -v haxe >/dev/null 2>&1; then
	printf "Haxe [at least at] version 4.3.7 is needed to setup and build this project.\n"
	printf "Please install it now (https://haxe.org/download/version/4.3.7/) and run this setup again.\n"
	read -n 1 -s -r -p "Press any key to continue..."
	exit 1
fi

cd "$(dirname "$0")/.."
haxe -cp commandline -D analyzer-optimize --run Main setup "$@"
# generally shell scripts dont pause at the end unlike batch scripts, sooooo
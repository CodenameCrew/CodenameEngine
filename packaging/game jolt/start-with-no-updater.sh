#!/bin/sh
# game jolt doesnt have launch options, so im shipping this file too inside its releases

cd "$(dirname "$0")" || exit 1
if [ -d CodenameEngine.app ]; then
	bin=CodenameEngine.app/Contents/MacOS/CodenameEngine
else
	bin=./CodenameEngine
fi

[ -x "$bin" ] || chmod +x "$bin" 2>/dev/null
exec "$bin" -no-update-check "$@"
#!/bin/sh
# Deploy the changed Jinki launcher/exploit files to the console over HTTP.
#
# Boot the console into recovery mode (hold MINUS at the launcher) so its HTTP
# server is listening, then run:  sh deploy.sh <switch-ip>
# The IP comes from the arg, else $NS2_CONSOLE / $NS2_HOST
# (same resolution as upload-semi-untethered.cjs).
#
# core.lua / inject.lua / http.lua are PROTECTED in http.lua: each is PUT to a
# temp name, COMPILED on the console's own Lua VM, and only moved over the live
# file if it compiles (os.rename, falling back to a read+write copy). core.lua
# loads in both the exploit and recovery paths, so the compile gate runs before
# anything overwrites it. This script deploys only the files that change often;
# a first-time / full upload is done with tools/upload-semi-untethered.cjs.
set -e
SAVE="$(cd "$(dirname "$0")/../save" && pwd)"
HOST="${1:-${NS2_CONSOLE:-${NS2_HOST:-}}}"
if [ -z "$HOST" ]; then
	echo "no Switch IP: pass it (sh tools/deploy.sh <switch-ip>) or set NS2_CONSOLE" >&2
	exit 1
fi

deploy() {
	DST="$1"; SRC="$SAVE/$DST"; TMP="tmp_$DST"
	echo "--- $DST ($(wc -c < "$SRC") bytes) ---"
	curl -sS -X PUT --data-binary @"$SRC" "http://$HOST:8080/save?path=$TMP"; echo
	# compile the temp on the console's real Lua VM before touching the live file
	CHK="local fi=io.open('save:/$TMP','rb'); local s=fi:read('*a'); fi:close()
local f,err=(loadstring or load)(s,'$TMP')
if f then print('SYNTAX_OK') else print('SYNTAX_ERR '..tostring(err)) end"
	RESP=$(curl -sS -X POST "http://$HOST:8080/eval" --data-binary "$CHK")
	echo "$RESP"
	case "$RESP" in
		*SYNTAX_OK*) ;;
		*) echo "!!! $DST did NOT compile -- live file left untouched. Aborting."
		   curl -sS -X DELETE "http://$HOST:8080/delete?path=$TMP" >/dev/null 2>&1 || true
		   exit 1 ;;
	esac
	# compiled ok: move temp over the live protected file
	MV="local ok=os.rename('save:/$TMP','save:/$DST')
if not ok then
  local fi=io.open('save:/$TMP','rb'); local d=fi:read('*a'); fi:close()
  local fo=io.open('save:/$DST','wb'); fo:write(d); fo:close()
  print('copied '..#d..' bytes')
else print('renamed') end"
	curl -sS -X POST "http://$HOST:8080/eval" --data-binary "$MV"; echo
	curl -sS -X DELETE "http://$HOST:8080/delete?path=$TMP" >/dev/null 2>&1 || true
}

deploy core.lua
deploy inject.lua
deploy http.lua
deploy s2_main.lua
deploy inject2.lua
deploy s2_kh_ro.lua

echo "--- commit to NAND ---"
curl -sS -X PUT --data-binary "ok" "http://$HOST:8080/save?path=commit_touch.txt"; echo
curl -sS -X DELETE "http://$HOST:8080/delete?path=commit_touch.txt" >/dev/null 2>&1 || true

echo "--- verify ---"
curl -sS -X POST "http://$HOST:8080/eval" --data-binary \
'for _,p in ipairs({"save:/core.lua","save:/inject.lua","save:/http.lua","save:/s2_main.lua","save:/inject2.lua","save:/s2_kh_ro.lua"}) do
  local f=io.open(p,"rb"); if f then local d=f:read("*a"); f:close(); print(p.." size="..#d) else print(p.." MISSING") end
end'; echo
echo "DONE. Reboot and test both paths."

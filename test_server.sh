#!/usr/bin/env bash
# test_server.sh -- the server with the example page; a folder plays the script. Linux with curl, after build.sh.
#   bash test_server.sh
set -u
cd "$(dirname "$0")"
T=$(mktemp -d); P=8637; U=http://127.0.0.1:$P; H=$U/hello
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT
pass=0; bad=0
check() { local what="$1"; shift; if "$@"; then pass=$((pass+1)); else bad=$((bad+1)); echo "FAIL  $what"; fi; }
is() { [ "$1" = "$2" ] || { echo "      got: $1, expected: $2"; return 1; }; }
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
until_() { for _ in $(seq 60); do "$@" 2>/dev/null && return 0; sleep 0.05; done; return 1; }
mkdir -p "$T/add/hello" "$T/add/other"; cp example/index.html "$T/add/hello/"; echo secret > "$T/add/other/index.html"; echo secret > "$T/add/hello/notes.txt"
sed "s#/data/mpc-addins/hello#$T#" example/web.conf > "$T/add/hello/web.conf"
build/live-web-server -f -b 127.0.0.1 -p $P -d "$T/shm" -a "$T/add" 2> "$T/log" & PID=$!
until_ curl -sf -o /dev/null $U/api/info
check "the list for programs" is "$(curl -s $U/api/info)" '{"app":"live-web-server","api":1,"apps":[{"id":"hello","name":"Hello"}]}'
check "the page" cmp -s example/index.html <(curl -s $H/)
check "a folder without web.conf is no app" is "$(code $U/other/)" 404
check "other files are not served" is "$(code $H/notes.txt)$(code $H/web.conf)" 404404
check "nothing outside" is "$(code --path-as-is $H/../other/index.html)" 404
# a file
check "no settings yet" is "$(code $H/api/file/settings)" 404
S='{"kind":"hello-settings","a":1}'
check "a new file" is "$(code -X PUT -H 'If-None-Match: *' --data-binary "$S" $H/api/file/settings | cut -c1)" 2
check "is there" is "$(curl -s $H/api/file/settings)" "$S"
check "not over a version you do not know" is "$(code -X PUT -H 'If-None-Match: *' --data-binary "$S" $H/api/file/settings)" 412
check "pages from elsewhere may not" is "$(code -X PUT -H 'Origin: http://evil.example' -H 'If-None-Match: *' --data-binary "$S" $H/api/file/settings)" 403
# a shared folder
mkdir -p "$T/a/One Two/Skins" "$T/m/x/S/Three" "$T/out"; echo '{"s":1}' > "$T/a/One Two/Skins/T.json"; echo png > "$T/m/x/S/Three/p.png"; echo '{"s":2}' > "$T/out/o.json"
echo '<script>' > "$T/a/One Two/x.html"; echo '{}' > "$T/a/.hidden.json"; ln -s "$T/out/o.json" "$T/a/link.json"; mkdir "$T/m/x/S/One Two"; echo '{"s":3}' > "$T/m/x/S/One Two/late.json"
printf 'share skins = %s/a\nshare skins = %s/m/*/S\n' "$T" "$T" >> "$T/add/hello/web.conf"
check "the folders in it" is "$(curl -s $H/api/share/skins/)" '["One Two","One Two","Three"]'
check "a file" is "$(curl -s "$H/api/share/skins/One%20Two/Skins/T.json")" '{"s":1}'
check "one from the second folder" is "$(curl -s "$H/api/share/skins/Three/p.png")$(curl -s "$H/api/share/skins/One%20Two/late.json")" 'png{"s":3}'
E=$(curl -sI "$H/api/share/skins/Three/p.png" | tr -d '\r' | sed -n 's/^ETag: //p')
check "not again what the browser has" is "$(code -H "If-None-Match: $E" "$H/api/share/skins/Three/p.png")" 304
check "no pages, nothing hidden, no links out" is "$(code "$H/api/share/skins/One%20Two/x.html")$(code $H/api/share/skins/.hidden.json)$(code $H/api/share/skins/link.json)" 404404404
check "nothing outside of it" is "$(code --path-as-is $H/api/share/skins/../out/o.json)$(code "$H/api/share/skins/%2e%2e/out/o.json")$(code "$H/api/share/skins/Three/%2e%2e/%2e%2e/%2e%2e/%2e%2e/out/o.json")" 404404404
check "no such share" is "$(code $H/api/share/other/a.json)$(code "$H/api/share/skins/%zz.json")$(code $H/api/share/skins)" 404404404
# the way to the script and back
curl -sN $H/api/events > "$T/events" & E=$!
check "somebody looks" until_ test -e "$T/shm/hello/watch"
echo '{"volume":50}' > "$T/shm/hello/new"; mv "$T/shm/hello/new" "$T/shm/hello/live.json"
check "the picture arrives" until_ grep -q '"volume":50' "$T/events"
curl -s -o /dev/null --data-binary $'=volume 7\n=volume 9\n+knob 2\n+knob 3\n!go' $H/api/do
check "lines for the script" until_ test -s "$T/shm/hello/do"
check "the newest, the sum, every one" is "$(sort "$T/shm/hello/do" | tr '\n' ';')" "$(printf '!go\n+knob 5\n=volume 9\n' | sort | tr '\n' ';')"
kill $E; wait $E 2>/dev/null
check "nobody looks any more" until_ test ! -e "$T/shm/hello/watch"
check "it still runs" kill -0 $PID
echo "server: $pass passed, $bad failed"; [ $bad = 0 ]

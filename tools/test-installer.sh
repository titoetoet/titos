#! /bin/sh
# Host test of the installer (system/install/installer.sh, inside the built Titos.sh) and of
# scripts/autostart.sh, without a Kindle: a fake release served over HTTPS on 127.0.0.1 (a
# certificate made here, which curl is told to trust: the installer takes nothing but https), and
# /var/local, /mnt/us, /proc/usid moved into a temporary folder (installer.sh's TITOS_*).
#   tools/test-installer.sh        (mise run installer:test)
# shellcheck disable=SC2034 # out, status: read by check's eval
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d "${TMPDIR:-/tmp}/titos-installer-test.XXXXXX")
SERVER=
trap '[ -n "$SERVER" ] && kill $SERVER 2> /dev/null; rm -rf "$WORK"' EXIT
FAILED=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; FAILED=1; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

sh "$ROOT/deploy/installer-build.sh" "$WORK/site" > /dev/null
INSTALLER=$WORK/installer.sh
cp "$ROOT/system/install/installer.sh" "$INSTALLER"

# ------------------------------------------------------------------ Titos.sh, as sh_integration uses it

# Sourced (as the hooks are): nothing runs by itself, and the installer it writes is installer.sh.
out=$(cd "$WORK" && sh -c '. ./site/Titos.sh; type on_install on_run on_remove' 2>&1)
check "Titos.sh sourced: defines the three hooks" 'echo "$out" | grep -q "on_remove is a"'
(cd "$WORK" && TMPDIR=$WORK sh -c '. ./site/Titos.sh; titos_installer') > "$WORK/extracted.sh"
check "Titos.sh carries installer.sh unchanged" 'cmp -s "$WORK/extracted.sh" "$INSTALLER"'

# ------------------------------------------------------------------ a fake release

REL=$WORK/release
PKGSRC=$WORK/pkg
mkdir -p "$PKGSRC/titos/scripts" "$PKGSRC/titos/apps" "$PKGSRC/settings" "$REL"
echo "0.9.0 4242 abc1234" > "$PKGSRC/titos/VERSION"
printf '#! /bin/sh\necho titos\n' > "$PKGSRC/titos/titos"
chmod +x "$PKGSRC/titos/titos"
echo 'echo loop' > "$PKGSRC/titos/titos.sh"
echo 'echo settings' > "$PKGSRC/titos/apps/settings.sh"
printf '#! /bin/sh\n' > "$PKGSRC/settings/settings"
cp "$ROOT/deploy/kindle-install.sh" "$ROOT/system/scripts/post-update.sh" "$ROOT/system/scripts/kindle-setup.sh" \
	"$ROOT/system/scripts/autostart.sh" "$ROOT/system/scripts/kindle-model.sh" "$PKGSRC/titos/scripts/"
mkdir -p "$PKGSRC/titos/scripts/kindle/progress"
cp "$ROOT/system/custom-mode.sh" "$ROOT/system/kaf-holder.lua" "$ROOT/system/progress.sh" "$ROOT/system/kpm-app.sh" \
	"$ROOT/system/upstart/titos.conf" "$PKGSRC/titos/scripts/kindle/"
cp "$ROOT/system/progress/layout.sh" "$PKGSRC/titos/scripts/kindle/progress/"
cp "$ROOT/system/emergency.sh" "$PKGSRC/titos/scripts/kindle/titos-autostart.sh"
cp "$ROOT/system/applications/titos.sh" "$PKGSRC/titos/scripts/kindle/titos-launcher.sh"
tar -C "$PKGSRC" -czf "$REL/titos-0.9.0-b4242-oasis3.tar.gz" titos settings
SIZE=$(stat -c %s "$REL/titos-0.9.0-b4242-oasis3.tar.gz")
SHA=$(sha256sum "$REL/titos-0.9.0-b4242-oasis3.tar.gz" | cut -d ' ' -f 1)
manifest() {
	cat > "$REL/latest.json" <<- EOF
	{
	  "version": "0.9.0",
	  "build": 4242,
	  "notes": "Test.",
	  "min_build": 0,
	  "packages": {
	    "oasis2": {
	      "url": "titos-0.9.0-b4242-oasis2.tar.gz",
	      "size": 1,
	      "sha256": "00",
	      "minisig": "titos-0.9.0-b4242-oasis2.tar.gz.minisig",
	      "unpacked": 1
	    },
	    "oasis3": {
	      "url": "${2:-titos-0.9.0-b4242-oasis3.tar.gz}",
	      "size": $SIZE,
	      "sha256": "$1",
	      "minisig": "titos-0.9.0-b4242-oasis3.tar.gz.minisig",
	      "unpacked": 100
	    }
	  }
	}
	EOF
}
manifest "$SHA"

# HTTPS, with a certificate of its own for 127.0.0.1; curl (the installer's too) trusts it.
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 \
	-keyout "$WORK/key.pem" -out "$WORK/cert.pem" > /dev/null 2>&1
export CURL_CA_BUNDLE=$WORK/cert.pem
python3 -I - "$REL" "$WORK/cert.pem" "$WORK/key.pem" "$WORK/port" > /dev/null 2>&1 <<- 'EOF2' &
	import functools, http.server, os, ssl, sys
	class Handler(http.server.SimpleHTTPRequestHandler):
	    # /to-http/<file>: sent on to the same file over plain http (HTTP_PORT, written later).
	    def do_GET(self):
	        if self.path.startswith("/to-http/"):
	            port = open(sys.argv[4] + ".http").read().strip()
	            self.send_response(302)
	            self.send_header("Location", "http://127.0.0.1:%s/%s" % (port, self.path[9:]))
	            self.end_headers()
	        else:
	            super().do_GET()
	handler = functools.partial(Handler, directory=sys.argv[1])
	server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
	context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
	context.load_cert_chain(sys.argv[2], sys.argv[3])
	server.socket = context.wrap_socket(server.socket, server_side=True)
	open(sys.argv[4] + ".new", "w").write(str(server.server_address[1]))
	os.rename(sys.argv[4] + ".new", sys.argv[4])
	server.serve_forever()
EOF2
SERVER=$!
i=0
until [ -s "$WORK/port" ] && curl -fs -o /dev/null "https://127.0.0.1:$(cat "$WORK/port")/latest.json"; do
	i=$((i + 1)); [ $i -lt 50 ] || { echo "The test server didn't start." >&2; exit 1; }; sleep 0.1
done
PORT=$(cat "$WORK/port")
# The same files over plain http, for the redirect the installer must not follow.
python3 -I - "$REL" "$WORK/port.http" > /dev/null 2>&1 <<- 'EOF2' &
	import functools, http.server, os, sys
	handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=sys.argv[1])
	server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
	open(sys.argv[2] + ".new", "w").write(str(server.server_address[1]))
	os.rename(sys.argv[2] + ".new", sys.argv[2])
	server.serve_forever()
EOF2
SERVER="$SERVER $!"
i=0
until [ -s "$WORK/port.http" ] && curl -fsL -o /dev/null "https://127.0.0.1:$PORT/to-http/latest.json"; do
	i=$((i + 1)); [ $i -lt 50 ] || { echo "The test's http server didn't start." >&2; exit 1; }; sleep 0.1
done

# One Kindle: /var/local, /mnt/us, /proc/usid. $1: a serial number.
kindle() {
	K=$WORK/kindle
	rm -rf "$K"
	mkdir -p "$K/local" "$K/us/documents" "$K/state" "$K/lib"
	echo "$1" > "$K/usid"
	export TITOS_RELEASES="https://127.0.0.1:$PORT/" TITOS_LOCAL=$K/local TITOS_USERSTORE=$K/us TITOS_USID=$K/usid TITOS_LIB=$K/lib \
		TITOS_STATE=$K/state TITOS_HANDOFF_FILE=$K/handoff.json TITOS_QUIET=1 TITOS_NO_START=1 \
		TITOS_EMERGENCY=$K/us/emergency.sh TITOS_AUTOSTART=$K/us/custom/titos-autostart.sh TITOS_UPSTART=$K/upstart-titos.conf
}

# ------------------------------------------------------------------ install

kindle G000WP0000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Oasis 3: Titos installed" '[ -x "$K/local/titos/titos" ] && [ -f "$K/local/titos/VERSION" ]'
check "Oasis 3: the apps beside it" '[ -f "$K/local/settings/settings" ]'
check "Oasis 3: /mnt/us/custom set up" '[ -f "$K/us/custom/custom-mode.sh" ] && [ -f "$K/us/custom/titos-autostart.sh" ] && [ -f "$K/us/custom/progress/layout.sh" ]'
check "Oasis 3: opens at startup, nothing asked" 'grep -q "titos-autostart.sh" "$K/us/emergency.sh" && ! [ -e "$K/local/titos/.welcome" ] && ! [ -e "$K/handoff.json" ]'
check "Oasis 3: nothing left behind" '! [ -e "$K/local/.titos-install" ] && ! [ -e "$K/us/.titos-install" ] && ! [ -e "$K/state/titos-installer.lock" ]'
check "Oasis 3: no error in the Library" '! [ -e "$K/us/documents/Titos install - error.txt" ]'

# Again (the Library indexed Titos.sh again): nothing downloaded, nothing changed.
touch "$K/local/titos/mark"
kill -STOP $SERVER
TITOS_QUIET=1 sh "$INSTALLER" install > /dev/null 2>&1
kill -CONT $SERVER
check "Installed already: left as it is" '[ -f "$K/local/titos/mark" ] && ! [ -e "$K/us/documents/Titos install - error.txt" ]'

# Paperwhite 12: installed, but nothing written on the root file system (no upstart job, mntroot
# never run), no flag; how to turn opening at startup on is in the Library.
kindle G003460000000000
mkdir -p "$K/bin"
printf '#! /bin/sh\necho "$@" >> "%s"\n' "$K/mntroot.log" > "$K/bin/mntroot"
chmod +x "$K/bin/mntroot"
PATH=$K/bin:$PATH sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Paperwhite 12: Titos installed" '[ -x "$K/local/titos/titos" ] && ! [ -e "$K/us/documents/Titos install - error.txt" ]'
check "Paperwhite 12: the root file system untouched, not opened at startup" '! [ -e "$K/mntroot.log" ] && ! [ -e "$K/upstart-titos.conf" ] && ! [ -e "$K/local/titos/autostart" ] && ! [ -e "$K/us/emergency.sh" ] && ! sh "$K/local/titos/scripts/autostart.sh" status > /dev/null'
check "Paperwhite 12: how to turn it on, in the Library" 'grep -q TITOS_AUTOSTART_ON "$K/us/documents/Titos - open at startup.txt"'

kindle G000LP0000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Oasis 2: its package (missing here) not found, nothing installed" '! [ -e "$K/local/titos" ] && grep -q "stopped" "$K/us/documents/Titos install - error.txt"'

# The firmware's float ABI decides, not the model: an Oasis 3 on a soft-float firmware.
kindle G000WP0000000000
: > "$K/lib/ld-linux.so.3"
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Oasis 3 on a soft-float firmware: the soft-float package (missing here), nothing installed" '! [ -e "$K/local/titos" ] && grep -q "stopped" "$K/us/documents/Titos install - error.txt"'

# …and a hard-float loader: the hard-float package, on an Oasis 2 too.
kindle G000LP0000000000
: > "$K/lib/ld-linux-armhf.so.3"
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Oasis 2 on a hard-float firmware: the hard-float package" '[ -x "$K/local/titos/titos" ]'

# An old serial whose characters 4 to 6 are a Paperwhite 12's code (3H5): never the Paperwhite's
# package, refused.
kindle B0133H5000000000
: > "$K/lib/ld-linux-armhf.so.3"
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Old serial (B0133H5…): refused" '! [ -e "$K/local/titos" ] && grep -q "isn.t one Titos runs on" "$K/us/documents/Titos install - error.txt"'

kindle B0D4000000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Paperwhite 2 (old serial, B0D4…): refused" '! [ -e "$K/local/titos" ] && grep -q "isn.t one Titos runs on" "$K/us/documents/Titos install - error.txt"'

kindle B0000000000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Another Kindle: refused, nothing installed" '! [ -e "$K/local/titos" ] && grep -q "isn.t one Titos runs on" "$K/us/documents/Titos install - error.txt"'

manifest 0000000000000000000000000000000000000000000000000000000000000000
kindle G000WP0000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Damaged download: refused, nothing installed" '! [ -e "$K/local/titos" ] && ! [ -e "$K/local/settings" ] && grep -q "damaged" "$K/us/documents/Titos install - error.txt"'
manifest "$SHA"
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Tried again: installed, the error gone" '[ -x "$K/local/titos/titos" ] && ! [ -e "$K/us/documents/Titos install - error.txt" ]'

# https only: the releases' address, and the download the manifest names.
kindle G000WP0000000000
TITOS_RELEASES="http://127.0.0.1:$PORT/" sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Releases over http: refused, nothing fetched" '! [ -e "$K/local/titos" ] && ! [ -e "$K/us/.titos-install/latest.json" ] && grep -q "isn.t https" "$K/us/documents/Titos install - error.txt"'
for url in "http://127.0.0.1:$PORT/titos-0.9.0-b4242-oasis3.tar.gz" "ftp://127.0.0.1/titos-0.9.0-b4242-oasis3.tar.gz"; do
	manifest "$SHA" "$url"
	kindle G000WP0000000000
	sh "$INSTALLER" install > /dev/null 2>&1 || true
	check "Manifest naming a download over ${url%%:*}: refused, nothing downloaded" '! [ -e "$K/local/titos" ] && ! ls "$K/us/.titos-install" | grep -q titos- && grep -q "isn.t https" "$K/us/documents/Titos install - error.txt"'
done
# An https address that redirects to http (the test's curl follows it, see above): not followed.
manifest "$SHA" "https://127.0.0.1:$PORT/to-http/titos-0.9.0-b4242-oasis3.tar.gz"
kindle G000WP0000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Download redirected from https to http: not followed, nothing installed" '! [ -e "$K/local/titos" ] && grep -q "stopped" "$K/us/documents/Titos install - error.txt"'
manifest "$SHA" "https://127.0.0.1:$PORT/titos-0.9.0-b4242-oasis3.tar.gz"
kindle G000WP0000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true
check "Manifest naming a download over https: installed" '[ -x "$K/local/titos/titos" ]'
manifest "$SHA"
kindle G000WP0000000000
sh "$INSTALLER" install > /dev/null 2>&1 || true

# ------------------------------------------------------------------ autostart.sh

AS=$K/local/titos/scripts/autostart.sh
sh "$AS" on > /dev/null
check "autostart on: emergency.sh calls titos-autostart.sh" 'grep -q "titos-autostart.sh" "$K/us/emergency.sh" && sh "$AS" status > /dev/null'
sh "$AS" on > /dev/null
check "autostart on twice: one block" '[ "$(grep -c "titos-autostart.sh" "$K/us/emergency.sh")" = 1 ]'
sh "$AS" off > /dev/null
check "autostart off: Titos' emergency.sh gone" '! [ -e "$K/us/emergency.sh" ] && ! sh "$AS" status > /dev/null'

printf '#!/bin/sh\necho theirs\nexit 0\n' > "$K/us/emergency.sh"
sh "$AS" on > /dev/null
check "someone else's emergency.sh: the block goes before their exit" '[ "$(sed -n 2p "$K/us/emergency.sh")" = "# >>> titos autostart (Settings > This Kindle > Open at startup)" ] && grep -q "echo theirs" "$K/us/emergency.sh"'
sh "$AS" off > /dev/null
check "someone else's emergency.sh: theirs again, as it was" '[ "$(cat "$K/us/emergency.sh")" = "$(printf "#!/bin/sh\necho theirs\nexit 0")" ]'

cp "$ROOT/system/emergency.sh" "$K/us/emergency.sh"
check "Titos' older emergency.sh counts as on" 'sh "$AS" status > /dev/null'
sh "$AS" on > /dev/null
check "Titos' older emergency.sh: replaced by the block" '! grep -q titos-autostarted "$K/us/emergency.sh" && grep -q "titos autostart" "$K/us/emergency.sh"'
cp "$ROOT/system/emergency.sh" "$K/us/emergency.sh"
sh "$AS" off > /dev/null
check "Titos' older emergency.sh: off takes it away" '! [ -e "$K/us/emergency.sh" ]'

echo G00346000000000 > "$K/usid"
FLAG=$K/local/titos/autostart
sh "$AS" on > /dev/null
check "Paperwhite 12: an upstart job and the flag, not emergency.sh" '[ -f "$K/upstart-titos.conf" ] && [ -f "$FLAG" ] && ! [ -e "$K/us/emergency.sh" ] && sh "$AS" status > /dev/null'
check "Paperwhite 12: the job reads the flag" 'grep -q "/var/local/titos/autostart" "$K/upstart-titos.conf"'
touch -d @1 "$K/upstart-titos.conf"
sh "$AS" off > /dev/null
check "Paperwhite 12: off takes the flag away, the job stays untouched" '! [ -e "$FLAG" ] && [ "$(stat -c %Y "$K/upstart-titos.conf")" = 1 ] && ! sh "$AS" status > /dev/null'
sh "$AS" on > /dev/null
check "Paperwhite 12: on again, only the flag" '[ -f "$FLAG" ] && [ "$(stat -c %Y "$K/upstart-titos.conf")" = 1 ] && sh "$AS" status > /dev/null'

# An older job (before 2026-12-19: no flag, always on): on, and off replaces it once.
grep -v "titos/autostart" "$ROOT/system/upstart/titos.conf" > "$K/upstart-titos.conf"
rm -f "$FLAG"
check "Paperwhite 12: an older job counts as on" 'sh "$AS" status > /dev/null'
sh "$AS" off > /dev/null
check "Paperwhite 12: off replaces an older job with one that reads the flag" 'grep -q "/var/local/titos/autostart" "$K/upstart-titos.conf" && ! sh "$AS" status > /dev/null'
sh "$AS" purge > /dev/null
check "Paperwhite 12: purge takes the job away" '! [ -e "$K/upstart-titos.conf" ] && ! [ -e "$FLAG" ]'

# The root file system, with a fake mntroot (and /proc/mounts): left writable is said, not hidden.
mkdir -p "$WORK/bin"
cat > "$WORK/bin/mntroot" <<- 'EOF2'
	#! /bin/sh
	# $1 rw|ro; MNTROOT_STUCK=1: ro fails (busy), as on a Kindle with a file open for writing.
	[ "$1" = ro ] && [ "${MNTROOT_STUCK:-0}" = 1 ] && { echo "mount: / is busy" >&2; exit 1; }
	echo "/dev/root / ext3 $1,relatime 0 0" > "$TITOS_MOUNTS"
EOF2
chmod +x "$WORK/bin/mntroot"
export TITOS_MOUNTS=$K/mounts
# The battery and the charger: $1 %, $2 the charger (1: plugged in).
power() {
	mkdir -p "$K/power/bd71827_bat" "$K/power/bd71827_ac"
	echo "$1" > "$K/power/bd71827_bat/capacity"
	echo Discharging > "$K/power/bd71827_bat/status"
	echo "$2" > "$K/power/bd71827_ac/online"
}
export TITOS_POWER=$K/power
echo "/dev/root / ext3 ro,relatime 0 0" > "$TITOS_MOUNTS"
# Not on the charger and the battery low, or unreadable: the root file system isn't written.
power 29 0
status=0
PATH=$WORK/bin:$PATH sh "$AS" on > /dev/null 2>&1 || status=$?
check "Paperwhite 12, battery 29 %, no charger: exit status 3, nothing written, no flag" '[ $status = 3 ] && ! [ -e "$K/upstart-titos.conf" ] && ! [ -e "$FLAG" ] && grep -q " ro," "$TITOS_MOUNTS" && ! sh "$AS" status > /dev/null'
rm -rf "$K/power"
status=0
PATH=$WORK/bin:$PATH sh "$AS" on > /dev/null 2>&1 || status=$?
check "Paperwhite 12, battery unreadable: exit status 3, nothing written" '[ $status = 3 ] && ! [ -e "$K/upstart-titos.conf" ] && ! [ -e "$FLAG" ]'
power 5 1
PATH=$WORK/bin:$PATH sh "$AS" on > /dev/null 2>&1
check "Paperwhite 12, battery 5 % on the charger: job installed" '[ -f "$K/upstart-titos.conf" ] && [ -f "$FLAG" ] && grep -q " ro," "$TITOS_MOUNTS"'
power 5 0
status=0
PATH=$WORK/bin:$PATH sh "$AS" purge > /dev/null 2>&1 || status=$?
check "Paperwhite 12, purge with the battery low: exit status 3, the job stays, off all the same" '[ $status = 3 ] && [ -f "$K/upstart-titos.conf" ] && ! [ -e "$FLAG" ] && ! sh "$AS" status > /dev/null'
power 30 0
PATH=$WORK/bin:$PATH sh "$AS" purge > /dev/null 2>&1
check "Paperwhite 12, battery 30 %: purge takes the job away" '! [ -e "$K/upstart-titos.conf" ]'
echo "/dev/root / ext3 ro,relatime 0 0" > "$TITOS_MOUNTS"
PATH=$WORK/bin:$PATH sh "$AS" on > /dev/null 2>&1
check "Paperwhite 12, mntroot: job installed, / read-only again" '[ -f "$K/upstart-titos.conf" ] && grep -q " ro," "$TITOS_MOUNTS" && ! [ -e "$K/local/titos/rootfs-writable" ]'
rm -f "$K/upstart-titos.conf"
status=0
PATH=$WORK/bin:$PATH MNTROOT_STUCK=1 sh "$AS" on > /dev/null 2>&1 || status=$?
check "Paperwhite 12, mntroot ro failing: exit status 1, said in info.log and rootfs-writable" '[ $status = 1 ] && [ -f "$K/local/titos/rootfs-writable" ] && grep -q "STILL WRITABLE" "$K/local/titos/info.log"'
PATH=$WORK/bin:$PATH sh "$AS" purge > /dev/null 2>&1
check "Paperwhite 12, mntroot working again: read-only, the warning gone" 'grep -q " ro," "$TITOS_MOUNTS" && ! [ -e "$K/local/titos/rootfs-writable" ]'

# An old serial that reads as a Paperwhite 12's in characters 4 to 6 (B0133H5…, 90533W…): the
# block in emergency.sh, as on the Oasis, never the upstart job (nor mntroot, which fails here).
rm -f "$K/upstart-titos.conf" "$FLAG"
for serial in B0133H5000000000 90533W0000000000; do
	echo "$serial" > "$K/usid"
	PATH=$WORK/bin:$PATH MNTROOT_STUCK=1 sh "$AS" on > /dev/null 2>&1
	check "Old serial $serial: emergency.sh, no upstart job, / untouched" 'grep -q "titos-autostart.sh" "$K/us/emergency.sh" && ! [ -e "$K/upstart-titos.conf" ] && ! [ -e "$FLAG" ] && grep -q " ro," "$TITOS_MOUNTS"'
	PATH=$WORK/bin:$PATH MNTROOT_STUCK=1 sh "$AS" purge > /dev/null 2>&1
	check "Old serial $serial: purge, emergency.sh only" '! [ -e "$K/us/emergency.sh" ] && grep -q " ro," "$TITOS_MOUNTS"'
done
unset TITOS_MOUNTS TITOS_POWER
echo G000WP0000000000 > "$K/usid"

# ------------------------------------------------------------------ one list of Kindles

# The device codes and the two kinds of serial numbers: the same in device.rs, kindle-model.sh and
# installer.sh (a code in one list only would send that Kindle down another one's path).
. "$ROOT/system/scripts/kindle-model.sh"
# installer.sh's platform(), alone (the installer itself runs when sourced).
awk '/^platform\(\) \{/ { on = 1 } on { print } on && /^}/ { exit }' "$INSTALLER" > "$WORK/platform.sh"
python3 -I - "$ROOT/crates/graphics/src/device.rs" > "$WORK/serials" <<- 'EOF2'
	import re, sys
	src = open(sys.argv[1]).read()
	for model in ("koa2", "koa3", "pw12"):
	    body = re.search(r"const %s_CODES[^=]*= \[([^\]]*)\]" % model.upper(), src).group(1)
	    for c in re.findall(r'"([0-9A-Z]+)"', body):
	        print(model, "G00%s0000000000" % c)
	        # The same characters 4 to 6 in an old serial: never this model.
	        print("none", "B0D%s0000000000" % c)
	        print("none", "901%s0000000000" % c)
EOF2
mismatch=""
while read -r want serial; do
	printf %s "$serial" > "$WORK/usid1"
	got=$(kindle_model "$WORK/usid1" || echo none)
	case $want in koa2) plat=oasis2 ;; koa3 | pw12) plat=oasis3 ;; *) plat=none ;; esac
	gotplat=$(USID=$WORK/usid1 sh -c '. "$1"; platform' _ "$WORK/platform.sh" || echo none)
	[ "$got" = "$want" ] && [ "$gotplat" = "$plat" ] || mismatch="$mismatch $serial($want: $got, $gotplat)"
done < "$WORK/serials"
[ -s "$WORK/serials" ] || mismatch="no codes read from device.rs"
check "device.rs, kindle-model.sh and installer.sh agree on every serial" '[ -z "$mismatch" ] || { echo "  $mismatch"; false; }'

# ------------------------------------------------------------------ remove (on_remove)

sh "$AS" on > /dev/null
cp "$WORK/site/Titos.sh" "$K/us/documents/Titos(1).sh"
sh "$INSTALLER" remove
check "One copy of Titos.sh deleted, another left: still opens at startup" 'sh "$AS" status > /dev/null'
rm -f "$K/us/documents/Titos(1).sh"
sh "$INSTALLER" remove
check "Titos.sh deleted from the Library: no longer opens at startup" '! sh "$AS" status > /dev/null && [ -x "$K/local/titos/titos" ]'

# ------------------------------------------------------------------ the KPM package (;kpm install titos)

check "kpm.json: the package titos, its artifact beside it" 'python3 -I -c "import json,sys,os; m=json.load(open(sys.argv[1])); a=m[\"packages\"][\"titos\"][\"artifacts\"][0]; sys.exit(not (m[\"manifest_version\"] == 2 and os.path.exists(os.path.join(os.path.dirname(sys.argv[1]), a[\"url\"])) and \"kindlehf\" in a[\"supported_platforms\"]))" "$WORK/site/kpm.json"'
kindle G000WP0000000000
PKGDIR=$K/us/kmc/kpm/packages/titos
mkdir -p "$PKGDIR"
tar -C "$PKGDIR" -xzf "$WORK"/site/titos_*.kpkg
check "The package: manifest, hooks and Titos.sh" '[ -f "$PKGDIR/manifest.json" ] && [ -f "$PKGDIR/install.sh" ] && [ -f "$PKGDIR/launch.sh" ] && [ -f "$PKGDIR/uninstall.sh" ] && cmp -s "$PKGDIR/Titos.sh" "$WORK/site/Titos.sh"'
# As kpm runs it: from the package's folder. The installer goes on in the background.
(cd "$PKGDIR" && sh install.sh > /dev/null)
i=0
while [ $i -lt 100 ] && ! { [ -x "$K/local/titos/titos" ] && ! [ -e "$K/state/titos-installer.lock" ]; }; do sleep 0.2; i=$((i + 1)); done
check "kpm install: Titos in the Library" 'cmp -s "$K/us/documents/Titos.sh" "$WORK/site/Titos.sh"'
check "kpm install: Titos installed in the background" '[ -x "$K/local/titos/titos" ] && [ -f "$K/local/settings/settings" ]'
check "kpm install: no local kpm package of the same id over it" '! [ -e "$K/us/Applications/Titos/titos.sh" ]'
sh "$K/local/titos/scripts/autostart.sh" on > /dev/null
(cd / && sh "$PKGDIR/uninstall.sh")
check "kpm uninstall: out of the Library, no longer at startup, Titos kept" '! [ -e "$K/us/documents/Titos.sh" ] && ! sh "$K/local/titos/scripts/autostart.sh" status > /dev/null && [ -x "$K/local/titos/titos" ]'

[ $FAILED = 0 ] && echo "All passed." || { echo "Some failed."; exit 1; }

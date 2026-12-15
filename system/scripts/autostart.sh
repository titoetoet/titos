#! /bin/sh
# Open Titos when the Kindle starts, or not (Settings → This Kindle → Open at startup, and the
# question the installer's first start asks: docs/titos/INSTALL.md).
#
#   sh autostart.sh on       Titos opens at boot, once a boot (~20 s after the Amazon UI is up)
#   sh autostart.sh off      it doesn't: open it from the Library ("Titos") or ;kpm launch titos
#   sh autostart.sh status   prints on or off (exit status 0 when on)
#
# Oasis 2 / Oasis 3: the jailbreak's kmc.conf runs /mnt/us/emergency.sh at framework_ready. That
# file may hold someone else's lines too, so Titos only owns a marked block in it, which calls
# /mnt/us/custom/titos-autostart.sh (system/emergency.sh). An emergency.sh that is Titos' own older
# version (the whole file, from `mise run kindle:install`) counts as on and is replaced.
# Paperwhite 12: /mnt/us isn't readable yet at framework_ready (docs/pw12/PORT.md §7c), so it's an
# upstart job on the root file system instead (system/upstart/titos.conf).
# Either way /mnt/us/DISABLE_LAUNCHER still stops it at boot.
#
# Paths can be moved for the tests (tools/test-autostart.sh).
EMERGENCY=${TITOS_EMERGENCY:-/mnt/us/emergency.sh}
AUTOSTART=${TITOS_AUTOSTART:-/mnt/us/custom/titos-autostart.sh}
UPSTART=${TITOS_UPSTART:-/etc/upstart/titos.conf}
USID=${TITOS_USID:-/proc/usid}
KIT=$(cd "$(dirname "$0")" && pwd)/kindle

BEGIN='# >>> titos autostart (Settings > This Kindle > Open at startup)'
END='# <<< titos autostart'
# What Titos' own older emergency.sh (the whole file) has and nothing else does.
LEGACY='titos-autostarted'

# Paperwhite 12: device codes as crates/graphics/src/device.rs (PW12_CODES).
pw12() {
	case $(cut -c 4-6 "$USID" 2> /dev/null) in
		33W | 33X | 346 | 349 | 3H3 | 3H5 | 3H8 | 3HA | 3J5 | 3JS) return 0 ;;
	esac
	return 1
}

has_block() {
	[ -f "$EMERGENCY" ] && grep -qF "$BEGIN" "$EMERGENCY"
}

legacy() {
	[ -f "$EMERGENCY" ] && ! has_block && grep -qF "$LEGACY" "$EMERGENCY"
}

# emergency.sh without Titos' block, to stdout.
without_block() {
	awk -v b="$BEGIN" -v e="$END" '$0 == b { skip = 1; next } $0 == e && skip { skip = 0; next } !skip' "$EMERGENCY"
}

# Replaced in one step: kmc may read it at any moment (a boot while this runs).
write_emergency() {
	cat > "$EMERGENCY.new" && mv -f "$EMERGENCY.new" "$EMERGENCY"
}

# Nothing left but a shebang and blank lines: Titos made the file, the file goes.
only_shebang() {
	! grep -qv -e '^#!' -e '^[[:space:]]*$' "$1"
}

block() {
	printf '%s\n' "$BEGIN"
	printf '[ -f %s ] && sh %s\n' "$AUTOSTART" "$AUTOSTART"
	printf '%s\n' "$END"
}

status() {
	if pw12; then
		[ -f "$UPSTART" ]
	else
		has_block || legacy
	fi
}

on_emergency() {
	[ -f "$AUTOSTART" ] || { echo "No $AUTOSTART: Titos isn't fully installed (scripts/kindle-setup.sh)." >&2; return 1; }
	has_block && return 0
	if [ ! -f "$EMERGENCY" ] || legacy; then
		{ echo '#!/bin/sh'; block; } | write_emergency
		return
	fi
	# Someone else's file: the block goes first (after the shebang), before any `exit` of theirs.
	if head -n 1 "$EMERGENCY" | grep -q '^#!'; then
		{ head -n 1 "$EMERGENCY"; block; tail -n +2 "$EMERGENCY"; } | write_emergency
	else
		{ block; cat "$EMERGENCY"; } | write_emergency
	fi
}

off_emergency() {
	if legacy; then
		rm -f "$EMERGENCY"
		return
	fi
	has_block || return 0
	without_block | write_emergency
	only_shebang "$EMERGENCY" && rm -f "$EMERGENCY"
	return 0
}

# The root file system is read-only but for this moment.
rootfs() {
	command -v mntroot > /dev/null 2>&1 || return 0
	mntroot "$1" > /dev/null 2>&1
}

on_upstart() {
	[ -f "$UPSTART" ] && return 0
	[ -f "$KIT/titos.conf" ] || { echo "No $KIT/titos.conf." >&2; return 1; }
	rootfs rw
	cp "$KIT/titos.conf" "$UPSTART.new" && mv -f "$UPSTART.new" "$UPSTART"
	ok=$?
	rootfs ro
	return $ok
}

off_upstart() {
	[ -f "$UPSTART" ] || return 0
	rootfs rw
	rm -f "$UPSTART"
	ok=$?
	rootfs ro
	return $ok
}

case $1 in
	on)
		if pw12; then on_upstart; else on_emergency; fi || exit 1
		sync
		echo on ;;
	off)
		# Both: a block left from before is no use on the Paperwhite either.
		off_emergency || exit 1
		if pw12; then off_upstart || exit 1; fi
		sync
		echo off ;;
	status)
		if status; then echo on; else echo off; exit 1; fi ;;
	*)
		echo "Usage: $0 on|off|status" >&2
		exit 2 ;;
esac

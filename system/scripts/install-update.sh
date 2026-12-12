#! /bin/sh
# Install an update package (docs/titos/UPDATE.md §5): Titos and the apps on the ui crate, one
# version for the whole system. Run by titos.sh while Titos is stopped, from a copy in /tmp (it
# replaces scripts/ while it runs):
#   sh install-update.sh /var/local/titos PACKAGE.tar.gz UNPACKED_KB
#
# The package holds titos/ (with VERSION) and one folder per app (settings/, notes/…), each
# installed into the folder beside Titos' (/var/local/<app>) by kindle-install.sh, which keeps
# what it replaced in <folder>/.prev. Titos' .prev/.dirs lists the folders of this update:
# scripts/rollback.sh puts them all back. An older package, Titos' folder alone, still installs.
# Exit status 0: installed. Otherwise nothing changed: every folder is its old version, whole.
set -e
TITOS=$1
PKG=$2
UNPACKED=${3:-0}
[ -d "$TITOS" ] && [ -f "$PKG" ] || { echo "Usage: $0 TITOS_DIR PACKAGE [UNPACKED_KB]" >&2; exit 2; }
ROOT=$(cd "$TITOS/.." && pwd)
STAGE=$TITOS/.update-stage
MARGIN=${KINDLE_INSTALL_MARGIN:-4096}

# The installed version's installer and rollback: the new ones replace them half-way through.
TMP=/tmp/titos-install-update.$$
rm -rf "$TMP"
mkdir -p "$TMP"
cp "$TITOS/scripts/kindle-install.sh" "$TITOS/scripts/rollback.sh" "$TMP/"
trap 'rm -rf "$TMP" "$STAGE"' EXIT

# The version kept from the last update goes: the room is for this one.
if [ -f "$TITOS/.prev/.dirs" ]; then
	while read -r d; do
		case $d in "" | titos | */* | .*) continue ;; esac
		rm -rf "${ROOT:?}/$d/.prev"
	done < "$TITOS/.prev/.dirs"
fi
rm -rf "$TITOS/.prev" "$STAGE"

free=$(df -kP "$TITOS" | awk 'NR == 2 { print $4 }')
if [ $((UNPACKED + MARGIN)) -gt "$free" ]; then
	echo "Not enough room: the update needs ${UNPACKED} KB (+${MARGIN} KB), there are ${free} KB." >&2
	exit 1
fi
mkdir -p "$STAGE"
gzip -dc "$PKG" | tar -C "$STAGE" -xf -

if ! [ -f "$STAGE/titos/VERSION" ]; then
	# Titos' folder alone (packages before the apps came with it).
	mkdir "$STAGE.titos"
	mv "$STAGE" "$STAGE.titos/titos"
	mv "$STAGE.titos" "$STAGE"
fi
APPS=""
for f in "$STAGE"/*; do
	d=${f##*/}
	[ "$d" = titos ] && continue
	case $d in *[!a-z0-9-]*) echo "Bad folder in the package: $d" >&2; exit 1 ;; esac
	[ -d "$f" ] || { echo "Not a folder in the package: $d" >&2; exit 1; }
	APPS="$APPS $d"
done

# Titos first: its .prev holds .dirs.
KINDLE_INSTALL_FROM=$STAGE/titos KINDLE_INSTALL_KEEP=.prev sh "$TMP/kindle-install.sh" "$TITOS" titos apps
echo titos > "$TITOS/.prev/.dirs"
for d in $APPS; do
	if KINDLE_INSTALL_FROM=$STAGE/$d KINDLE_INSTALL_KEEP=.prev sh "$TMP/kindle-install.sh" "$ROOT/$d" "$d"; then
		echo "$d" >> "$TITOS/.prev/.dirs"
	else
		# This one is its old version again (kindle-install.sh); the ones before it too.
		echo "Installing $d failed: putting back the previous version." >&2
		sh "$TMP/rollback.sh" "$TITOS" >&2 || true
		exit 1
	fi
done
echo "Installed $(cat "$TITOS/VERSION" 2> /dev/null):${APPS:- Titos only}."

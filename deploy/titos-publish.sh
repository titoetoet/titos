#! /bin/sh
# Upload the release in target/titos-release/ (mise run titos:release) where the Kindles look for
# updates (docs/titos/UPDATE.md §3). The manifest goes last: a Kindle never sees a manifest whose
# tarball isn't there yet.
#
#   TITOS_RELEASE_DEST=github:OWNER/REPO   a GitHub release vVERSION-bBUILD (gh, logged in); the
#                                         Kindle's [update] url is then
#                                         https://github.com/OWNER/REPO/releases/latest/download/
#   TITOS_RELEASE_DEST=host:/srv/titos/     anything rsync takes; the Kindle's url is where it's served
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=$ROOT/target/titos-release
DEST=$TITOS_RELEASE_DEST

[ -n "$DEST" ] || { echo "TITOS_RELEASE_DEST: github:OWNER/REPO or an rsync destination." >&2; exit 1; }
set -- "$OUT"/titos-*.tar.gz
[ -f "$1" ] && [ $# = 1 ] || { echo "Not one release in $OUT: mise run titos:release." >&2; exit 1; }
PKG=$1
MANIFEST=$OUT/latest.json
[ -f "$MANIFEST" ] || MANIFEST=$OUT/beta.json
[ -f "$MANIFEST" ] && [ -f "$PKG.minisig" ] || { echo "Missing the manifest or the signature in $OUT." >&2; exit 1; }

# titos-0.1.0-b1234-oasis3.tar.gz → v0.1.0-b1234
TAG=v$(basename "$PKG" | sed 's/^titos-\(.*-b[0-9]*\)-.*$/\1/')

case $DEST in
	github:*)
		REPO=${DEST#github:}
		# releases/latest/ never points at a prerelease: the beta channel needs its own host.
		[ "${MANIFEST##*/}" = latest.json ] || { echo "Beta releases: an rsync destination, not GitHub." >&2; exit 1; }
		# Created as a draft with the tarball first, published with the manifest: "latest"
		# only ever points at a complete release.
		gh release create "$TAG" --repo "$REPO" --draft --title "Titos $TAG" --notes-file /dev/null "$PKG" "$PKG.minisig"
		gh release upload "$TAG" --repo "$REPO" "$MANIFEST"
		gh release edit "$TAG" --repo "$REPO" --draft=false --latest
		;;
	*)
		rsync -v "$PKG" "$PKG.minisig" "$DEST"
		rsync -v "$MANIFEST" "$DEST"
		;;
esac
echo "Published $TAG to $DEST."

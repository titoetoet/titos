#! /bin/sh
# Host test of the release scripts (mise run release:test): no network, no real key, nothing
# published. A copy of the scripts in a throwaway git repository with a local "origin", and a
# fake `gh` that only writes down how it was called.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d "${TMPDIR:-/tmp}/titos-release-test.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
FAILED=0
# Nothing of the caller's settings (mise.toml points at the real key and repository).
unset TITOS_RELEASE_DIRTY TITOS_RELEASE_OUT TITOS_RELEASE_DIST TITOS_RELEASE_APPS TITOS_RELEASE_CHANNEL \
	TITOS_RELEASE_NOTES TITOS_PUBLISHED_MANIFEST TITOS_PUBLISH_FIRST TITOS_SIGN_KEY KINDLE_TARGET
export TITOS_RELEASE_DEST=github:example/none
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid

# expect NAME STATUS TEXT COMMAND…: its exit status (0, or 1 for any failure) and a piece of its output.
expect() {
	name=$1 want=$2 text=$3
	shift 3
	got=0
	"$@" > "$WORK/out" 2>&1 || got=1
	if [ $got = "$want" ] && { [ -z "$text" ] || grep -qF -- "$text" "$WORK/out"; }; then
		echo "ok   $name"
	else
		echo "FAIL $name (exit $got, want $want with \"$text\")"
		sed 's/^/     | /' "$WORK/out"
		FAILED=1
	fi
}

# ------------------------------------------------------------------ release-guard.sh

git init -q --bare -b main "$WORK/origin.git"
git clone -q "$WORK/origin.git" "$WORK/repo" 2> /dev/null
R=$WORK/repo
cd "$R"
git checkout -q -B main
mkdir deploy
cp "$ROOT"/deploy/*.sh "$ROOT"/deploy/*.py deploy/
git add . && git commit -q -m one && git push -q origin main
expect "HEAD is origin/main" 0 "" deploy/release-guard.sh
git commit -q --allow-empty -m two
expect "a commit that isn't pushed: refused" 1 "0 commits behind, 1 ahead" deploy/release-guard.sh
git push -q origin main
git reset -q --hard HEAD~1
# The remote-tracking branch is stale too: only a fetch can tell.
git update-ref refs/remotes/origin/main HEAD
expect "behind main, not fetched: refused" 1 "1 commits behind, 0 ahead" deploy/release-guard.sh
expect "behind main: titos-release.sh refuses" 1 "isn't origin/main" deploy/titos-release.sh
expect "behind main, TITOS_RELEASE_DIRTY=1: goes on" 0 "Not for a release" env TITOS_RELEASE_DIRTY=1 deploy/release-guard.sh
git remote set-url origin "$WORK/gone.git"
expect "main can't be fetched: refused" 1 "Can't fetch origin/main" deploy/release-guard.sh
git remote set-url origin "$WORK/origin.git"
git merge -q --ff-only origin/main 2> /dev/null || git pull -q --ff-only origin main

# ------------------------------------------------------------------ titos-publish.sh

mkdir "$WORK/bin"
cat > "$WORK/bin/gh" << EOF2
#! /bin/sh
echo "gh \$*" >> "$WORK/gh.log"
EOF2
chmod +x "$WORK/bin/gh"
PATH=$WORK/bin:$PATH
O=$WORK/release
export TITOS_RELEASE_OUT=$O
release() { # BUILD: a finished release of it in $O
	rm -rf "$O"
	mkdir "$O"
	for p in oasis2 oasis3; do
		echo "$p" > "$O/titos-0.1.0-b$1-$p.tar.gz"
		echo sig > "$O/titos-0.1.0-b$1-$p.tar.gz.minisig"
	done
	echo "{\"build\": $1, \"packages\": {\"oasis2\": {}, \"oasis3\": {}}}" > "$O/latest.json"
}
published() { echo "{\"version\": \"0.1.0\", \"build\": $1}" > "$WORK/published.json"; }
export TITOS_PUBLISHED_MANIFEST=$WORK/published.json
no_gh() {
	if [ -e "$WORK/gh.log" ]; then echo "FAIL $1: gh was called"; cat "$WORK/gh.log"; FAILED=1; rm -f "$WORK/gh.log"; fi
}

published 1663
release 1592
expect "lower build than the published: refused" 1 "Build 1592 isn't higher than the published build 1663" deploy/titos-publish.sh
release 1663
expect "same build: refused" 1 "isn't higher" deploy/titos-publish.sh
release 1664
echo '<html>not found</html>' > "$WORK/published.json"
expect "published manifest isn't one: refused" 1 "No build number in the published manifest" deploy/titos-publish.sh
echo '{"build": "9999"}' > "$WORK/published.json"
expect "published build isn't a number: refused" 1 "No build number in the published manifest" deploy/titos-publish.sh
rm "$WORK/published.json"
expect "published manifest can't be read: refused" 1 "Can't read the published manifest" deploy/titos-publish.sh
expect "published manifest can't be read (URL): refused" 1 "Can't read the published manifest" \
	env TITOS_PUBLISHED_MANIFEST="file://$WORK/none.json" deploy/titos-publish.sh
published 1663
sed -i 's/1664/1665/' "$O/latest.json"
expect "manifest of another build than the packages: refused" 1 "isn't build 1665" deploy/titos-publish.sh
no_gh "refused releases"

release 1664
expect "higher build: published" 0 "Published v0.1.0-b1664" deploy/titos-publish.sh
expect "… the packages in a draft first, latest last" 0 "" sh -c '
	[ "$(sed "s/ --.*//" "$1")" = "gh release create v0.1.0-b1664
gh release upload v0.1.0-b1664
gh release edit v0.1.0-b1664" ] && sed -n 3p "$1" | grep -q -- "--draft=false --latest"' - "$WORK/gh.log"
rm -f "$WORK/gh.log"
expect "higher build, manifest by URL: published" 0 "Published v0.1.0-b1664" \
	env TITOS_PUBLISHED_MANIFEST="file://$WORK/published.json" deploy/titos-publish.sh
rm -f "$WORK/gh.log" "$WORK/published.json"
expect "TITOS_PUBLISH_FIRST=1: nothing to compare with" 0 "Published v0.1.0-b1664" env TITOS_PUBLISH_FIRST=1 deploy/titos-publish.sh
rm -f "$WORK/gh.log"

if command -v rsync > /dev/null; then
	unset TITOS_PUBLISHED_MANIFEST
	mkdir "$WORK/www"
	export TITOS_RELEASE_DEST="$WORK/www/"
	expect "rsync, nothing there yet: refused" 1 "TITOS_PUBLISH_FIRST=1" deploy/titos-publish.sh
	expect "rsync, the first release" 0 "Published" env TITOS_PUBLISH_FIRST=1 deploy/titos-publish.sh
	expect "rsync, the same build again: refused" 1 "isn't higher than the published build 1664" deploy/titos-publish.sh
	release 1670
	expect "rsync, a higher build" 0 "Published: build 1664" deploy/titos-publish.sh
	export TITOS_RELEASE_DEST=github:example/none TITOS_PUBLISHED_MANIFEST="$WORK/published.json"
fi

# ------------------------------------------------------------------ fetch.sh

echo good > "$WORK/up.txt"
GOOD=$(sha256sum < "$WORK/up.txt" | cut -d ' ' -f 1)
F=$WORK/got.txt
is() { [ "$(cat "$F" 2> /dev/null)" = "$1" ] && ! [ -e "$F.part" ]; }
expect "download with the right sha256" 0 "Downloading" deploy/fetch.sh "file://$WORK/up.txt" "$F" "$GOOD"
expect "… is there" 0 "" is good
expect "there already: checked, not downloaded" 0 "" deploy/fetch.sh "file://$WORK/none" "$F" "$GOOD"
echo poisoned > "$F"
expect "another file in the cache: downloaded again" 0 "isn't the one expected" deploy/fetch.sh "file://$WORK/up.txt" "$F" "$GOOD"
expect "… is the right one" 0 "" is good
echo evil > "$WORK/up.txt"
rm "$F"
expect "download with another sha256: refused" 1 "Not used" deploy/fetch.sh "file://$WORK/up.txt" "$F" "$GOOD"
expect "… nothing left of it" 0 "" is ""
expect "download that fails: refused" 1 "Can't download" deploy/fetch.sh "file://$WORK/none" "$F" "$GOOD"

# ------------------------------------------------------------------ check-scripts.sh

mkdir -p "$WORK/dist/scripts"
expect "a dist/ without scripts: refused" 1 "No scripts" deploy/check-scripts.sh "$WORK/dist"
echo 'echo ok' > "$WORK/dist/titos.sh"
echo 'echo ok' > "$WORK/dist/scripts/z last.sh"
expect "scripts that parse" 0 "" deploy/check-scripts.sh "$WORK/dist"
echo 'if true; then echo' > "$WORK/dist/scripts/broken.sh"
expect "one that doesn't, not the last: refused" 1 "broken.sh doesn't parse" deploy/check-scripts.sh "$WORK/dist"

[ $FAILED = 0 ] && echo "All passed."
exit $FAILED

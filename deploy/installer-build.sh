#! /bin/sh
# Build the install page (docs/titos/INSTALL.md): the page the Kindle's browser opens and the
# Titos.sh its Install button downloads, into target/site/ (or $1). Published to GitHub Pages by
# .github/workflows/pages.yml; `mise run installer:build` to look at it.
#
# Titos.sh is system/install/Titos.sh with the icon (system/install/icon.png, as a data: URI:
# sh_integration reads it from the header) and system/install/installer.sh put in.
#   TITOS_SITE_VERSION   the line under the title (default: the latest release, if it's reachable)
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:-$ROOT/target/site}
SRC=$ROOT/system/install

grep -qx 'TITOS_INSTALLER_EOF' "$SRC/installer.sh" && { echo "installer.sh has the here-document's end line." >&2; exit 1; }
sh -n "$SRC/installer.sh"

rm -rf "$OUT"
mkdir -p "$OUT"
ICON="data:image/png;base64,$(base64 -w 0 "$SRC/icon.png")"
python3 -I - "$SRC/Titos.sh" "$SRC/installer.sh" "$ICON" "$OUT/Titos.sh" <<'EOF'
import sys
template, installer, icon, out = sys.argv[1:]
text = open(template).read()
body = open(installer).read().rstrip("\n")
assert text.count("@ICON@") == 1 and text.count("@INSTALLER@") == 1
text = text.replace("@ICON@", icon).replace("@INSTALLER@", body)
# sh_integration reads the header from the first six lines.
head = text.split("\n")[:6]
assert head[1] == "# Name: Titos" and head[3].startswith("# Icon: data:image/png;base64,") and head[4] == "# UseHooks", head
open(out, "w", newline="\n").write(text)
EOF
sh -n "$OUT/Titos.sh"

VERSION=$TITOS_SITE_VERSION
if [ -z "$VERSION" ]; then
	M=$(curl -fsSL --max-time 20 https://github.com/titoetoet/titos/releases/latest/download/latest.json 2> /dev/null) || M=
	if [ -n "$M" ]; then
		VERSION=$(printf '%s' "$M" | python3 -I -c 'import json,sys; m=json.load(sys.stdin); print("Version %s (build %s): %s" % (m["version"], m["build"], m.get("notes", "")))') || VERSION=
	fi
fi
python3 -I - "$SRC/index.html" "$VERSION" "$OUT/index.html" <<'EOF'
import html, sys
src, version, out = sys.argv[1:]
open(out, "w").write(open(src).read().replace("@VERSION@", html.escape(version) or "The latest release"))
EOF
cp "$SRC/icon.png" "$OUT/icon.png"
# The check of what the installer relies on (docs/titos/INSTALL.md §4).
cp "$SRC/test.html" "$SRC/hook-test.sh" "$OUT/"
sh -n "$OUT/hook-test.sh"
# GitHub Pages: no Jekyll.
: > "$OUT/.nojekyll"
ls -l "$OUT"

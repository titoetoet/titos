#!/bin/sh
# ;kpm uninstall titos: the Library entry goes, and Titos no longer opens at startup. Titos itself
# (/var/local/titos), the books, notes and settings stay: open it again with ;kpm install titos.
# With a file (or folder) named TITOS_UNINSTALL at the top of the Kindle's drive, Titos itself is
# removed too (installer.sh purge: the notes and settings are saved on the drive first). Asked
# for that way, not done by every uninstall: kpm may run this script for other reasons.
US=${TITOS_USERSTORE:-/mnt/us}
DIR=$(dirname "$0")
if [ -e "$US/TITOS_UNINSTALL" ]; then
	sh "$DIR/Titos.sh" purge
	exit 0
fi
rm -f "$US/documents/Titos.sh"
sh "$DIR/Titos.sh" remove
echo "Titos no longer opens at startup; Titos itself, your notes and settings are still on the Kindle."
echo "To remove them too: make an empty file named TITOS_UNINSTALL at the top of the Kindle's drive,"
echo "then ;kpm install titos and ;kpm uninstall titos again."
exit 0

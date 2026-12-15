#!/bin/sh
# Name: Titos hook test
# Author: Titos
# UseHooks
# DontUseFBInk
#
# Checks, on a Kindle, what the installer (Titos.sh) relies on: that the browser saves a .sh
# under documents/ and that sh_integration runs its hooks (docs/titos/INSTALL.md §4). Downloaded
# from https://titoetoet.github.io/titos/test.html. It only writes /mnt/us/titos-hook-test.txt
# (shown in the Library as "titos-hook-test" once the Kindle indexes it); delete both after.

titos_hook_test() {
	out=/mnt/us/documents/titos-hook-test.txt
	{
		echo "== $1 $(date '+%F %T')"
		echo "user: $(id 2> /dev/null)"
		echo "\$0: $0, pwd: $(pwd)"
		echo "found: $(find /mnt/us/documents -name 'hook-test*.sh' 2> /dev/null | tr '\n' ' ')"
		echo "fbink: $(ls /mnt/us/libkh/bin/fbink 2> /dev/null), su: $(ls /var/local/mkk/su 2> /dev/null)"
		echo "curl: $(command -v curl), sha256sum: $(command -v sha256sum), setsid: $(command -v setsid)"
		echo "usid: $(cut -c 1-6 /proc/usid 2> /dev/null)"
		echo "free /mnt/us: $(df -kP /mnt/us | awk 'NR == 2 { print $4 }') KB, /var/local: $(df -kP /var/local | awk 'NR == 2 { print $4 }') KB"
		curl -fsS -o /dev/null --max-time 20 https://github.com/titoetoet/titos/releases/latest/download/latest.json && echo "github: reachable" || echo "github: NOT reachable"
	} >> "$out" 2>&1
}

on_install() { titos_hook_test on_install; }
on_run() { titos_hook_test on_run; }
on_remove() { titos_hook_test on_remove; }

case ${0##*/} in
	*.sh) titos_hook_test "run as a script (no hooks)" ;;
esac

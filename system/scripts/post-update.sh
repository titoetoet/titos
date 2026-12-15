#! /bin/sh
# Runs on the Kindle after a new Titos is installed, by `mise run titos:deploy` and by an update
# (titos.sh, docs/titos/UPDATE.md §5.1): removes what older Titos left and this one no longer uses.
# Safe to run again.
#   sh scripts/post-update.sh /var/local/titos
APP=${1:-/var/local/titos}
cd "$APP" || exit 1

# Primitive Browser's launcher (Titos opens web pages itself now: Reader, Full page).
rm -f apps/browser.sh
# Plato's JSON keyboard layouts (the keyboard is ui::kbd now).
rm -rf keyboard-layouts

# The boot starter (/mnt/us/emergency.sh, run by the jailbreak's kmc at framework_ready): an older
# one started Titos again each time the Amazon UI came back. Only replaced when it's Titos'
# (it names titos.sh) and differs: a user's own emergency.sh is left alone.
if [ -f scripts/emergency.sh ] && [ -f /mnt/us/emergency.sh ] && grep -q 'titos/titos.sh' /mnt/us/emergency.sh \
		&& ! cmp -s scripts/emergency.sh /mnt/us/emergency.sh ; then
	cp scripts/emergency.sh /mnt/us/emergency.sh.new && mv /mnt/us/emergency.sh.new /mnt/us/emergency.sh
fi

# The apps an update brought (deploy/titos-release.sh): what deploy/app-deploy.sh does for each
# from the computer, from their contrib/app.conf copied to scripts/app-conf/<app>.conf. Titos'
# Applications menu entries (TITOS_APP) came in apps/ already.
ROOT=$(cd .. && pwd)
for conf in scripts/app-conf/*.conf ; do
	[ -f "$conf" ] || continue
	id=${conf##*/}
	id=${id%.conf}
	(
		KPM='' CLEANUP='' CLEANUP_TITOS=''
		# shellcheck disable=SC1090
		. "./$conf"
		for p in $CLEANUP ; do rm -rf "${ROOT:?}/$id/$p" ; done
		for p in $CLEANUP_TITOS ; do rm -f "./$p" ; done
		# The Amazon UI's way in: a local kpm package (system/kpm-app.sh); kpm may not be there.
		if [ -n "$KPM" ] && [ -f "scripts/kpm/$id.sh" ] && [ -d /mnt/us/kmc/kpm ] ; then
			mkdir -p /mnt/us/custom "/mnt/us/Applications/$KPM"
			rm -f "/mnt/us/documents/$KPM.sh"
			cp scripts/kpm-app.sh /mnt/us/custom/kpm-app.sh
			cp "scripts/kpm/$id.sh" "/mnt/us/Applications/$KPM/$id.sh"
			sh /mnt/us/custom/kpm-app.sh add "$id" "$KPM" "/mnt/us/Applications/$KPM/$id.sh" > /dev/null || echo "kpm: $id not added"
		fi
	)
done
exit 0

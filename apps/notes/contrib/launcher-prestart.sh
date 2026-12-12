# Until 2026-12-06 the notes lived in /mnt/us/notes: move them here once (only when NOTES_DIR
# isn't set). The old folder goes only if the copy worked.
if [ -z "$NOTES_DIR" ] && [ -d /mnt/us/notes ] ; then
	mkdir -p data && cp -a /mnt/us/notes/. data/ && rm -rf /mnt/us/notes
fi

#!/bin/sh
# Re-freeze the working ALT p11 rootfs into assets/alt-p11-wk40-rootfs.zst.
#
# The snapshot is what makes CI reproducible: ALT has removed
# libwebkit2gtk-4.0 from its repositories, so the WebKit 4.0 half of the rootfs
# cannot be resolved from the mirror any more. Any change to the rootfs (for
# example installing the GStreamer media stack, see tools/install-gst-stack.sh)
# should be frozen back into the snapshot so builds do not have to redo it.
#
# The archive is written deterministically (sorted entries, zeroed mtimes and
# owner) so an unchanged rootfs produces an identical blob and Git LFS does not
# store a new object on every run.
#
# Usage: tools/freeze-rootfs.sh
set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$REPO_ROOT"

ROOTFS=${ALT_ROOTFS:-$REPO_ROOT/alt-rootfs}
SNAP=${SNAP:-$REPO_ROOT/assets/alt-p11-wk40-rootfs.zst}

[ -d "$ROOTFS/usr" ] || {
	echo "ERROR: $ROOTFS is not a populated ALT rootfs" >&2
	exit 1
}
command -v zstd >/dev/null || {
	echo "ERROR: zstd not available" >&2
	exit 1
}
[ -f "$ROOTFS/usr/lib64/libwebkit2gtk-4.0.so.37" ] || {
	echo "ERROR: $ROOTFS has no WebKit2GTK-4.0, refusing to freeze a broken rootfs" >&2
	exit 1
}

# Do not freeze build leftovers: the /work copy of this repo, package caches,
# pseudo filesystems and the rpm download cache.
echo "Freezing $ROOTFS -> $SNAP"
tar --numeric-owner --owner=0 --group=0 --sort=name --mtime='@0' \
	--exclude='./proc/*' --exclude='./sys/*' --exclude='./dev/*' \
	--exclude='./work' --exclude='./tmp/*' \
	--exclude='./var/cache/rpm' --exclude='./var/cache/apt' \
	--exclude='./.cache-rpms' \
	-C "$ROOTFS" -cf - . \
	| zstd -19 -T0 --long -q -o "$SNAP.tmp"

mv -f "$SNAP.tmp" "$SNAP"
echo "  $(du -h "$SNAP" | cut -f1)  $(sha256sum "$SNAP" | cut -d' ' -f1)"
echo
echo "Commit the new snapshot with Git LFS:"
echo "  git add $SNAP && git commit -m 'assets: refresh frozen ALT p11 rootfs'"

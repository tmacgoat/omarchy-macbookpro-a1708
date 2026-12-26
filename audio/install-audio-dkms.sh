#!/usr/bin/env bash
# Install the patched Cirrus Logic CS8409 speaker driver (snd_hda_macbookpro)
# for the 2017 13-inch MacBook Pro (MacBookPro14,1 / A1708) on Omarchy.
#
# Linux 7.3 turned struct hda_codec's jacktbl from an array into a linked list.
# The upstream davidjo driver still walks the old array, so this script applies
# linux73-jacktbl-linked-list.patch before building.
#
# DKMS source is installed as a real directory at /usr/src/snd_hda_macbookpro-0.1.
# It is never left as a symlink into /tmp, so later kernel updates can rebuild it.
#
# Run from a clone of this repo:
#   sudo bash audio/install-audio-dkms.sh
set -euo pipefail

NAME=snd_hda_macbookpro
VER=0.1
DST=/usr/src/${NAME}-${VER}
UPSTREAM=https://github.com/davidjo/snd_hda_macbookpro.git
# Commit the Linux 7.3 jacktbl patch was made against.
UPSTREAM_COMMIT=1931615d723899f64b352e9e7ed2368c21c49728
KVER=${KVER:-$(uname -r)}

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
PATCH="${SCRIPT_DIR}/linux73-jacktbl-linked-list.patch"

if [[ ${EUID} -ne 0 ]]; then
    echo "Please run with sudo: sudo bash ${SCRIPT_DIR}/install-audio-dkms.sh" >&2
    exit 1
fi

for cmd in git patch dkms make gcc; do
    command -v "$cmd" >/dev/null || { echo "Missing required command: $cmd" >&2; exit 1; }
done

[[ -f $PATCH ]] || { echo "Missing patch: $PATCH" >&2; exit 1; }
[[ -d /lib/modules/$KVER/build ]] || { echo "Kernel headers for $KVER not found (install linux-omarchy-headers)" >&2; exit 1; }

# The linked-list jacktbl landed in Linux 7.3. Older kernels need the unpatched driver.
kbase=${KVER%%-*}
kmajor=${kbase%%.*}
krest=${kbase#*.}
kminor=${krest%%.*}
if (( kmajor < 7 || (kmajor == 7 && kminor < 3) )); then
    echo "Kernel $KVER is older than 7.3. This patch is for the Linux 7.3+ linked-list jacktbl." >&2
    exit 1
fi

WORK=$(mktemp -d /var/tmp/snd_hda_macbookpro-build.XXXXXX)
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

echo "==> Fetching davidjo/snd_hda_macbookpro at ${UPSTREAM_COMMIT}"
git clone --quiet "$UPSTREAM" "$WORK/src"
git -C "$WORK/src" checkout --quiet "$UPSTREAM_COMMIT"

echo "==> Applying Linux 7.3 jacktbl linked-list patch"
patch -d "$WORK/src" -p0 --forward < "$PATCH"

echo "==> Removing stale DKMS entry ${NAME}/${VER}"
dkms remove -m "$NAME" -v "$VER" --all || true
rm -rf "/var/lib/dkms/${NAME}"

echo "==> Installing patched source into $DST"
# rm -rf drops a dangling symlink (the old install pointed /usr/src here at /tmp).
rm -rf "$DST"
cp -a "$WORK/src" "$DST"
rm -rf "$DST/.git" "$DST/build"
chown -R root:root "$DST"

if [[ -L $DST ]]; then
    echo "Refusing to continue: $DST is a symlink" >&2
    exit 1
fi
resolved=$(readlink -f "$DST")
case "$resolved" in
    /tmp|/tmp/*|/var/tmp|/var/tmp/*)
        echo "Refusing to continue: $DST resolves to $resolved" >&2
        exit 1
        ;;
esac
[[ $resolved == "$DST" ]] || { echo "Refusing to continue: $DST resolves to $resolved" >&2; exit 1; }

echo "==> dkms add / build / install for $KVER"
dkms add -m "$NAME" -v "$VER"
dkms build -m "$NAME" -v "$VER" -k "$KVER"
dkms install -m "$NAME" -v "$VER" -k "$KVER"
depmod -a "$KVER"

dkms_src=$(readlink -f "/var/lib/dkms/${NAME}/${VER}/source" || true)
case "$dkms_src" in
    /tmp|/tmp/*|/var/tmp|/var/tmp/*|"")
        echo "DKMS source is not permanent: '${dkms_src}'" >&2
        exit 1
        ;;
esac
if [[ $dkms_src != "$DST" ]]; then
    echo "DKMS source is $dkms_src, expected $DST" >&2
    exit 1
fi

echo
echo "==> Result"
dkms status -m "$NAME" || dkms status
modinfo -k "$KVER" snd-hda-codec-cs8409 | grep -E "^(filename|vermagic|srcversion)" || true
echo "DKMS source: $dkms_src"
echo
echo "Installed for the next boot. Reboot to load the new speaker driver."

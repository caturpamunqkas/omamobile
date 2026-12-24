#!/bin/sh
# SPDX-License-Identifier: MIT
# Runs inside an aarch64 Alpine container. Only files under /out change.
set -eu

: "${KERNEL_RELEASE:?KERNEL_RELEASE must be passed in}"

apk add --no-cache cpio gcc musl-dev gzip python3 dropbear

stage=/tmp/joyeuse-initramfs
mkdir -p "$stage"
apk --root "$stage" --initdb --no-cache \
  --repositories-file /etc/apk/repositories --keys-dir /etc/apk/keys add \
  alpine-baselayout busybox busybox-extras dropbear iproute2 util-linux \
  e2fsprogs e2fsprogs-extra

mkdir -p "$stage/proc" "$stage/sys" "$stage/dev" "$stage/run" "$stage/root/.ssh" \
  "$stage/usr/local/bin" "$stage/etc/dropbear"
ln -s ../usr/lib/modules "$stage/lib/modules"
ln -s ../usr/lib/firmware "$stage/lib/firmware"

cp /input/key.pub "$stage/root/.ssh/authorized_keys"
chmod 700 "$stage/root/.ssh"
chmod 600 "$stage/root/.ssh/authorized_keys"

hostkey=/out/dropbear_ed25519_host_key
if [ ! -s "$hostkey" ]; then
  umask 077
  dropbearkey -t ed25519 -f "$hostkey" >/dev/null 2>&1
fi
cp "$hostkey" "$stage/etc/dropbear/dropbear_ed25519_host_key"
chmod 600 "$stage/etc/dropbear/dropbear_ed25519_host_key"
chown "${OUT_UID:-0}:${OUT_GID:-0}" "$hostkey"

cp /input/init "$stage/init"
python3 /input/patch-init.py "$stage/init"
chmod 755 "$stage/init"

echo xiaomi,joyeuse > "$stage/etc/omamobile-compatible"
: > "$stage/etc/omamobile-ufs-rw"

echo 'Redmi Note 9 Pro (RAM probe)' > "$stage/etc/omamobile-usb-product"

gcc -Os -static -o "$stage/usr/local/bin/reboot-to" /input/reboot-to.c

chroot "$stage" /bin/busybox true
chroot "$stage" /usr/sbin/dropbear -h >/tmp/dropbear-help 2>&1 || [ "$?" = 1 ]
grep -q 'Dropbear' /tmp/dropbear-help

python3 - "$stage" <<'PY'
import os, sys
from pathlib import Path
root = Path(sys.argv[1])
for path in list(root.rglob('*')) + [root]:
    os.utime(path, (1790636353, 1790636353), follow_symlinks=False)
PY
(cd "$stage" && find . -print0 | sort -z | cpio --null --quiet -o -H newc --owner=0:0 --reproducible) \
  | gzip -n -9 > /out/initramfs.cpio.gz
chown "${OUT_UID:-0}:${OUT_GID:-0}" /out/initramfs.cpio.gz
echo "joyeuse initramfs built for $KERNEL_RELEASE"

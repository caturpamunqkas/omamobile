<!-- SPDX-License-Identifier: MIT -->
# joyeuse (Redmi Note 9 Pro): RAM-only first light

**Status (2026-12-25):** first light passed. `tools/joyeuse/build`'s `boot.img`
was `fastboot boot`ed on 7.3.0-rc6-omamobile-push1 with the mainline
`sm7125-xiaomi-joyeuse.dtb` and the Alpine initramfs: framebuffer console,
USB NCM + ACM, SSH, fed `qcom_wdt`, all 85 UFS partitions `ro=1`. Nothing was
flashed; see [NOTES.md] for the details.

joyeuse has one OS `boot` partition and the bootloader reports `slot-count:0`.
The descriptor is `BOOT_METHOD=ram-only`; the builder makes one `fastboot boot`
image and the initramfs keeps every UFS partition read-only.

## One non-obvious step

**`fastboot erase dtbo` is required before `fastboot boot` of a mainline DTB.**
With the stock `dtbo` partition present, ABL applies the JOYEUSE `dtbo` overlay
to the DTB we send; its fragments target stock-DTB symbols (`&mdss_mdp`,
`&ufshc_mem`, …) that the mainline DTB does not have, and the boot fails (black
screen, then the charger animation). Save the partition first and restore it
before booting Android again:

```sh
adb shell 'su -c "dd if=/dev/block/by-name/dtbo"' > dtbo-stock.img   # read-only
sha256sum dtbo-stock.img
adb reboot bootloader
fastboot erase dtbo
SSH_PUBKEY=~/.ssh/id_ed25519.pub tools/joyeuse/build
fastboot boot out/joyeuse/boot.img
# ... test ...
fastboot flash dtbo dtbo-stock.img   # restore
fastboot reboot
```

## Build and probe

Set `DEVICE=joyeuse` and build the kernel first (`bin/omamobile kernel`, needs
the `omamobile-build:24.04` image and the pinned toolchain). Then set
`SSH_PUBKEY` and run `tools/joyeuse/build`; it writes `out/joyeuse/boot.img`,
`initramfs.cpio.gz` and `SHA256SUMS`. The initramfs provides USB networking at
`172.16.42.1`, SSH on it (not on 0.0.0.0) and a getty on `ttyGS0`. Give the
laptop `172.16.42.2/24` on the phone's USB interface (a NetworkManager profile
or `ip addr add 172.16.42.2/24 dev <if>`). Do not commit the key or the images.

The image geometry is the phone's own stock boot header (v2, page 4096,
base 0, kernel `0x8000`, ramdisk `0x1000000`, tags `0x100`, dtb `0x1f00000`)
and is packed with the pinned `mkbootimg.py`.

## What remains

- Do not flash: a persistent install needs a CONTRIBUTING §3.1 entry for this
  single-slot phone and a verified read-only backup of the calibration
  partitions (`modemst1/2`, `fsg`, `persist`, `devinfo`, `modem`).
- Kernel log warnings to fix: `arm-smmu 5040000.iommu` deferred probe timeout
  (needs the interconnect/icc providers as built-in), `qcom-cpufreq-hw` ICC
  paths, `qcnoc-sc7180`/`gcc-sc7180` `sync_state()` pending.
- Next stages: display (simpledrm already works) and GPU (Adreno 618, a618
  freedreno), touch (FocalTech FTS on SPI1), then Wi-Fi (WCN3990).

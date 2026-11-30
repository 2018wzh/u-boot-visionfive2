#!/bin/sh
# SPDX-License-Identifier: GPL-2.0+
set -eu

root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
build="$root/vf2-build"
uboot="$build/u-boot"
sbi="$build/opensbi"
release="$build/release"
sdk=f24e9b2a93b957291d384cfd5b652f89bbd2735e
opensbi=1725bd71080960290fdde4499a58c25c09d5c8ee
spl_tool=b60da16be1b36453aa46599889c28310fd148fb8

mkdir -p "$uboot" "$sbi" "$build/conf" "$build/spl-tool" "$release"
export CROSS_COMPILE="${CROSS_COMPILE:-riscv64-linux-gnu-}"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(git -C "$root" log -1 --format=%ct)}"
jobs="${JOBS:-$(getconf _NPROCESSORS_ONLN)}"

curl -fLsS --retry 3 "https://codeload.github.com/starfive-tech/opensbi/tar.gz/$opensbi" \
    -o "$build/opensbi.tar.gz"
tar -xf "$build/opensbi.tar.gz" -C "$sbi" --strip-components=1
for file in Makefile spl_tool.c crc32.c; do
    curl -fLsS --retry 3 \
        "https://raw.githubusercontent.com/starfive-tech/soft_3rdpart/$spl_tool/spl_tool/$file" \
        -o "$build/spl-tool/$file"
done
curl -fLsS --retry 3 \
    "https://raw.githubusercontent.com/starfive-tech/VisionFive2/$sdk/conf/visionfive2-uboot-fit-image.its" \
    -o "$build/conf/visionfive2.its"

make -C "$root" O="$uboot" starfive_visionfive2_defconfig
make -C "$root" O="$uboot" -j"$jobs"
make -C "$sbi" -j"$jobs" PLATFORM=generic FW_TEXT_START=0x40000000 \
    FW_PAYLOAD_PATH="$uboot/u-boot.bin" \
    FW_FDT_PATH="$uboot/arch/riscv/dts/starfive_visionfive2.dtb"
make -C "$build/spl-tool"
"$build/spl-tool/spl_tool" -c -f "$uboot/spl/u-boot-spl.bin"
cp "$uboot/spl/u-boot-spl.bin.normal.out" "$release/"
sed 's|../work/opensbi/platform/generic/firmware/|../opensbi/build/platform/generic/firmware/|' \
    "$build/conf/visionfive2.its" > "$build/conf/firmware.its"
"$uboot/tools/mkimage" -f "$build/conf/firmware.its" -A riscv -O u-boot -T firmware \
    "$release/visionfive2_fw_payload.img"
"$uboot/tools/dumpimage" -l "$release/visionfive2_fw_payload.img"

# Keep each image inside its QSPI region and validate the SPL header and CRC.
python3 - "$release" <<'PY'
import pathlib
import struct
import sys
import zlib

release = pathlib.Path(sys.argv[1])
spl = (release / "u-boot-spl.bin.normal.out").read_bytes()
fit = release / "visionfive2_fw_payload.img"
version, length, header_size, crc = struct.unpack_from("<4I", spl, 0x284)
assert version == 0x01010101 and header_size == 0x400
assert 0 < length <= len(spl) - header_size and len(spl) <= 0xf0000
assert zlib.crc32(spl[header_size:header_size + length]) == crc
assert 0 < fit.stat().st_size <= 0xf00000
PY
(cd "$release" && sha256sum u-boot-spl.bin.normal.out visionfive2_fw_payload.img > SHA256SUMS)

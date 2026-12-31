#!/usr/bin/env bash
# Invoked by the Windows host from the repository root.
set -euo pipefail
task=$1
code=$2
vars=$3
if [[ $task == doctor ]]; then
    command -v qemu-system-x86_64
    command -v objdump
    for path in "$code" "$vars" /dev/kvm; do
        if [[ ! -r $path ]]; then echo "Missing or unreadable: $path" >&2; exit 1; fi
    done
    [[ -w /dev/kvm ]] || { echo 'KVM not writable' >&2; exit 1; }
    echo 'KVM and OVMF ready'
    exit 0
fi
tmp=$(mktemp -d /tmp/linos-boot.XXXXXXXX)
cleanup() {
    if [[ $tmp =~ ^/tmp/linos-boot\.[[:alnum:]]{8}$ && ! -L $tmp ]]; then
        rm -rf -- "$tmp"
    fi
}
trap cleanup EXIT
if [[ $task == purity ]]; then
    objdump -d -M intel build/desktop/EFI/BOOT/BOOTX64.EFI > "$tmp/kernel.txt"
    if grep -iE '\b(xmm|ymm|zmm)[0-9]|\[rsp-0x[0-9a-f]+\]' "$tmp/kernel.txt"; then exit 1; fi
    echo PURITY_OK
    exit 0
fi
cp "$vars" "$tmp/vars.fd"
cp -r build/desktop "$tmp/esp"
disk="$PWD/build/desktop.img"
mode=(-display gtk -serial stdio)
network=user,id=net0
if [[ $task == smoke || $task == demo ]]; then
    disk="$PWD/$4"
    if [[ $task == smoke ]]; then network+=,restrict=on; fi
fi
if [[ $task == selftest ]]; then
    cp "$disk" "$tmp/test.img"
    disk="$tmp/test.img"
    echo selftest > "$tmp/esp/APPS/TEST.MODE"
    mode=(-display none -serial file:build/serial.log -device isa-debug-exit,iobase=0xf4,iosize=0x04)
fi
qemu=(qemu-system-x86_64 -enable-kvm -cpu host -m 1024M -machine pc,vmport=on -vga std
      -drive "if=pflash,format=raw,readonly=on,file=$code"
      -drive "if=pflash,format=raw,file=$tmp/vars.fd"
      -drive "format=raw,file=fat:rw:$tmp/esp"
      -drive "file=$disk,format=raw,if=none,id=disk0"
      -device virtio-blk-pci,drive=disk0,disable-modern=on
      -netdev "$network" -device virtio-net-pci,netdev=net0,disable-modern=on)
if [[ $task == smoke ]]; then
    # shellcheck source=tools/desktop-smoke.sh
    source tools/desktop-smoke.sh
    desktop_smoke "$5" "${6:-desktop}"
elif [[ $task == selftest ]]; then
    rc=0
    timeout 45s "${qemu[@]}" "${mode[@]}" || rc=$?
    cat build/serial.log
    [[ $rc == 33 ]] && grep -q 'LINOS_SELF_TEST_PASS' build/serial.log || {
        echo "Guest self-test failed (QEMU exit $rc)" >&2
        exit 1
    }
else
    "${qemu[@]}" "${mode[@]}"
fi

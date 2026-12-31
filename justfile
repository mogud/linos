set shell := ["powershell.exe", "-NoProfile", "-Command"]

LIN := env("LIN_BIN", "lin")
SYSROOT := env("LIN_SYSROOT", "")
WSL_DISTRO := env("LINOS_WSL_DISTRO", "Ubuntu-24.04")
OVMF_CODE := env("LINOS_OVMF_CODE", "/usr/share/OVMF/OVMF_CODE_4M.fd")
OVMF_VARS := env("LINOS_OVMF_VARS", "/usr/share/OVMF/OVMF_VARS_4M.fd")
ESP_DIR := "build\\esp"
EFI_OUT := "build\\esp\\EFI\\BOOT\\BOOTX64.EFI"

default: build-all

build-kernel:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; New-Item -ItemType Directory -Force -Path "{{ESP_DIR}}\EFI\BOOT", "{{ESP_DIR}}\APPS" | Out-Null; & "{{LIN}}" build --bare --target x86_64-uefi --soft-float kernel -o "{{EFI_OUT}}"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

build-user:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; New-Item -ItemType Directory -Force -Path "{{ESP_DIR}}\APPS" | Out-Null; if (Test-Path "user\pal\lin.toml") { & "{{LIN}}" build --bare --target x86_64-none --static --soft-float user\pal -o "{{ESP_DIR}}\APPS\PAL.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\hello\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static apps\hello -o "{{ESP_DIR}}\APPS\HELLO.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\fault_test\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static apps\fault_test -o "{{ESP_DIR}}\APPS\FAULT.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }

build-all: build-user build-kernel

check-purity:
	$s = 'set -e; EFI="$PWD/build/esp/EFI/BOOT/BOOTX64.EFI"; TMP=/tmp/linos_disasm.txt; objdump -d -M intel "$EFI" > "$TMP"; XMM=$(grep -iE "\b(xmm|ymm|zmm)[0-9]" "$TMP" | wc -l); RZ=$(grep -iE "\[rsp-0x[0-9a-f]+\]" "$TMP" | wc -l); echo "XMM_YMM_ZMM_COUNT=$XMM"; echo "REDZONE_COUNT=$RZ"; test "$XMM" -eq 0; test "$RZ" -eq 0; echo PURITY_OK'; $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)); wsl -d "{{WSL_DISTRO}}" -- bash -c "echo $b | base64 -d | bash"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

run:
	$s = 'set -e; cp "{{OVMF_VARS}}" /tmp/linos_ovmf_vars.fd; exec qemu-system-x86_64 -enable-kvm -cpu host -m 512M -machine pc,vmport=on -vga std -drive if=pflash,format=raw,readonly=on,file="{{OVMF_CODE}}" -drive if=pflash,format=raw,file=/tmp/linos_ovmf_vars.fd -drive format=raw,file=fat:rw:"$PWD/build/esp" -serial stdio -display gtk'; $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)); wsl -d "{{WSL_DISTRO}}" -- bash -c "echo $b | base64 -d | bash"

run-headless:
	New-Item -ItemType Directory -Force -Path "build" | Out-Null; $s = 'set +e; cp "{{OVMF_VARS}}" /tmp/linos_ovmf_vars.fd; timeout 15s qemu-system-x86_64 -enable-kvm -cpu host -m 512M -machine pc,vmport=on -vga std -drive if=pflash,format=raw,readonly=on,file="{{OVMF_CODE}}" -drive if=pflash,format=raw,file=/tmp/linos_ovmf_vars.fd -drive format=raw,file=fat:rw:"$PWD/build/esp" -serial stdio -display none > "$PWD/build/serial.log" 2>&1; rc=$?; cat "$PWD/build/serial.log"; exit $rc'; $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)); wsl -d "{{WSL_DISTRO}}" -- bash -c "echo $b | base64 -d | bash"

test-loader:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; & "{{LIN}}" test kernel\loader; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

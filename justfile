set shell := ["powershell.exe", "-NoProfile", "-Command"]

LIN := env("LIN_BIN", "lin")
SYSROOT := env("LIN_SYSROOT", "")
RV32_DIR := env("RV32_DIR", "")
SCOPE_DIR := env("SCOPE_DIR", "")
WSL_DISTRO := env("LINOS_WSL_DISTRO", "Ubuntu-24.04")
OVMF_CODE := env("LINOS_OVMF_CODE", "/usr/share/OVMF/OVMF_CODE_4M.fd")
OVMF_VARS := env("LINOS_OVMF_VARS", "/usr/share/OVMF/OVMF_VARS_4M.fd")
ESP_DIR := "build\\esp"
EFI_OUT := "build\\esp\\EFI\\BOOT\\BOOTX64.EFI"
DISK_ROOT := "build\\disk_root"
DISK_IMG := "build\\disk.img"
DISK_MIB := "128"

default: build-all

build-kernel:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; New-Item -ItemType Directory -Force -Path "{{ESP_DIR}}\EFI\BOOT", "{{ESP_DIR}}\APPS" | Out-Null; & "{{LIN}}" build --bare --target x86_64-uefi --soft-float kernel -o "{{EFI_OUT}}"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

build-user:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; New-Item -ItemType Directory -Force -Path "{{ESP_DIR}}\APPS", "build\tools" | Out-Null; if (Test-Path "user\pal\lin.toml") { & "{{LIN}}" build --bare --target x86_64-none --static --soft-float user\pal -o "{{ESP_DIR}}\APPS\PAL.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\hello\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static apps\hello -o "{{ESP_DIR}}\APPS\HELLO.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\fault_test\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static apps\fault_test -o "{{ESP_DIR}}\APPS\FAULT.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\fs_test\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_fs=true apps\fs_test -o "{{ESP_DIR}}\APPS\FS_TEST.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\proc_test\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_fs=true -P pal_process=true apps\proc_test -o "{{ESP_DIR}}\APPS\PROC_TEST.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\thread_test\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_threads=true apps\thread_test -o "{{ESP_DIR}}\APPS\THREAD_TEST.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\net_test\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_net=true apps\net_test -o "{{ESP_DIR}}\APPS\NET_TEST.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\browser\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_fs=true -P pal_process=true -P pal_net=true apps\browser -o "{{ESP_DIR}}\APPS\BROWSER.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "apps\fetch\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_fs=true -P pal_process=true -P pal_net=true apps\fetch -o "{{ESP_DIR}}\APPS\FETCH.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; if (Test-Path "tools\mkfat32\lin.toml") { & "{{LIN}}" build tools\mkfat32 -o "build\tools\mkfat32.exe"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }

build-extras:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; New-Item -ItemType Directory -Force -Path "{{ESP_DIR}}\APPS" | Out-Null; $rv = if ("{{RV32_DIR}}" -ne "") { "{{RV32_DIR}}" } else { "..\rv32" }; if (Test-Path "$rv\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_fs=true -P pal_process=true "$rv" -o "{{ESP_DIR}}\APPS\RV32.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; $sc = if ("{{SCOPE_DIR}}" -ne "") { "{{SCOPE_DIR}}" } else { "..\scope" }; if (Test-Path "$sc\lin.toml") { & "{{LIN}}" build --bare --target riscv32-none --soft-float "$sc" -o "{{ESP_DIR}}\APPS\SCOPE.ELF"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }; $sr = if ("{{SYSROOT}}" -ne "") { "{{SYSROOT}}" } else { "..\lin" }; if (Test-Path "$sr\compiler\lin.toml") { & "{{LIN}}" build --target x86_64-custom --static -P pal_fs=true -P pal_process=true -P pal_threads=true "$sr\compiler" -o "{{ESP_DIR}}\APPS\LIN.A"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE } }

build-disk:
	$ErrorActionPreference = 'Stop'; New-Item -ItemType Directory -Force -Path "{{DISK_ROOT}}\apps", "{{DISK_ROOT}}\work\hello_self\src" | Out-Null; foreach ($pair in @(@("HELLO.A","hello.a"),@("FAULT.A","fault.a"),@("FS_TEST.A","fs_test.a"),@("PROC_TEST.A","proc_test.a"),@("THREAD_TEST.A","thread_test.a"),@("NET_TEST.A","net_test.a"),@("BROWSER.A","browser.a"),@("FETCH.A","fetch.a"),@("RV32.A","rv32.a"),@("SCOPE.ELF","scope.elf"),@("LIN.A","lin.a"))) { $src = Join-Path "{{ESP_DIR}}\APPS" $pair[0]; if (Test-Path $src) { Copy-Item -Force $src (Join-Path "{{DISK_ROOT}}\apps" $pair[1]) } }; $sr = if ("{{SYSROOT}}" -ne "") { "{{SYSROOT}}" } else { "..\lin" }; if (Test-Path "$sr\core") { $sysDst = "{{DISK_ROOT}}\sysroot"; if (Test-Path $sysDst) { Remove-Item -Recurse -Force $sysDst }; foreach ($sub in @("core","std","runtime")) { $subSrc = Join-Path $sr $sub; if (Test-Path $subSrc) { Get-ChildItem -Path $subSrc -Recurse -File | Where-Object { ($_.Extension -eq ".lin" -or $_.Name -eq "lin.toml") -and $_.Name -notlike "*_test.lin" -and $_.FullName -notmatch '\\(\.git|\.lin|build)\\' } | ForEach-Object { $rel = $_.FullName.Substring($sr.Length).TrimStart('\','/'); $dstFile = Join-Path $sysDst $rel; New-Item -ItemType Directory -Force -Path (Split-Path $dstFile -Parent) | Out-Null; Copy-Item -Force $_.FullName $dstFile } } } }; Set-Content -Path "{{DISK_ROOT}}\work\hello_self.lin" -Value "fun Main() {`n    Println(`"SELF_HOST_COMPILE_OK`")`n}`n" -NoNewline -Encoding ASCII; Set-Content -Path "{{DISK_ROOT}}\work\hello_self\lin.toml" -Value "[package]`nname = `"hello_self`"`nversion = `"0.1.0`"`nentry = `"src`"`n" -NoNewline -Encoding ASCII; Set-Content -Path "{{DISK_ROOT}}\work\hello_self\src\main.lin" -Value "fun Main() {`n    Println(`"SELF_HOST_COMPILE_OK`")`n}`n" -NoNewline -Encoding ASCII; Set-Content -Path "{{DISK_ROOT}}\readme.txt" -Value "Welcome to LinOS FAT32 disk!`nCommands: help, ip, ls /apps, scope, browser, fetch, lin --version." -NoNewline -Encoding ASCII; & "build\tools\mkfat32.exe" "{{DISK_IMG}}" {{DISK_MIB}} "{{DISK_ROOT}}"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

build-all: build-user build-extras build-disk build-kernel

check-purity:
	$s = 'set -e; EFI="$PWD/build/esp/EFI/BOOT/BOOTX64.EFI"; TMP=/tmp/linos_disasm.txt; objdump -d -M intel "$EFI" > "$TMP"; XMM=$(grep -iE "\b(xmm|ymm|zmm)[0-9]" "$TMP" | wc -l); RZ=$(grep -iE "\[rsp-0x[0-9a-f]+\]" "$TMP" | wc -l); echo "XMM_YMM_ZMM_COUNT=$XMM"; echo "REDZONE_COUNT=$RZ"; test "$XMM" -eq 0; test "$RZ" -eq 0; echo PURITY_OK'; $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)); wsl -d "{{WSL_DISTRO}}" -- bash -c "echo $b | base64 -d | bash"; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

run:
	$s = 'set -e; cp "{{OVMF_VARS}}" /tmp/linos_ovmf_vars.fd; exec qemu-system-x86_64 -enable-kvm -cpu host -m 1024M -machine pc,vmport=on -vga std -drive if=pflash,format=raw,readonly=on,file="{{OVMF_CODE}}" -drive if=pflash,format=raw,file=/tmp/linos_ovmf_vars.fd -drive format=raw,file=fat:rw:"$PWD/build/esp" -drive file="$PWD/build/disk.img",format=raw,if=none,id=disk0 -device virtio-blk-pci,drive=disk0,disable-modern=on -netdev user,id=net0 -device virtio-net-pci,netdev=net0,disable-modern=on -serial stdio -display gtk'; $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)); wsl -d "{{WSL_DISTRO}}" -- bash -c "echo $b | base64 -d | bash"

run-headless:
	New-Item -ItemType Directory -Force -Path "build" | Out-Null; $s = 'set +e; cp "{{OVMF_VARS}}" /tmp/linos_ovmf_vars.fd; timeout 30s qemu-system-x86_64 -enable-kvm -cpu host -m 1024M -machine pc,vmport=on -vga std -drive if=pflash,format=raw,readonly=on,file="{{OVMF_CODE}}" -drive if=pflash,format=raw,file=/tmp/linos_ovmf_vars.fd -drive format=raw,file=fat:rw:"$PWD/build/esp" -drive file="$PWD/build/disk.img",format=raw,if=none,id=disk0 -device virtio-blk-pci,drive=disk0,disable-modern=on -netdev user,id=net0 -device virtio-net-pci,netdev=net0,disable-modern=on -serial stdio -display none > "$PWD/build/serial.log" 2>&1; rc=$?; cat "$PWD/build/serial.log"; exit $rc'; $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($s)); wsl -d "{{WSL_DISTRO}}" -- bash -c "echo $b | base64 -d | bash"

test-loader:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; & "{{LIN}}" test kernel\loader; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

test-all:
	if ("{{SYSROOT}}" -ne "") { $env:LIN_SYSROOT = "{{SYSROOT}}" }; & "{{LIN}}" test kernel\loader; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; & "{{LIN}}" test kernel\fs; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; & "{{LIN}}" test tools\mkfat32; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }; & "{{LIN}}" test kernel\net; if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

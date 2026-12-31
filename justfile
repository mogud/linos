set shell := ["powershell.exe", "-NoProfile", "-Command"]

default: build-all

# Rebuild system files, carrying /work and other user files forward.
build-all:
    @& ./tools/build.ps1 all

build-kernel:
    @& ./tools/build.ps1 kernel

build-user:
    @& ./tools/build.ps1 user

build-extras:
    @& ./tools/build.ps1 extras

build-art:
    @& ./tools/build.ps1 art

build-disk:
    @& ./tools/build.ps1 disk

# Explicit reset keeps a backup of the previous desktop disk.
reset-work:
    @& ./tools/build.ps1 reset

doctor:
    @& ./tools/build.ps1 doctor

run:
    @& ./tools/build.ps1 run

# Boot a fresh example without touching the persistent disk.
demo:
    @& ./tools/build.ps1 demo

# Exercise the editor, browser and terminal in an isolated guest.
test-desktop:
    @& ./tools/build.ps1 smoke

run-headless:
    @& ./tools/build.ps1 selftest

check-site:
    @& ./tools/build.ps1 site

check-purity:
    @& ./tools/build.ps1 purity

test-loader:
    @& ./tools/build.ps1 loader

test-all:
    @& ./tools/build.ps1 test

# Build before the first boot. Later boots only need "just run".
desktop: build-all run

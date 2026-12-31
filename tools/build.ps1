# Windows host only. All guest code, including the disk builder, is written in Lin.
param([ValidateSet('all','kernel','user','extras','art','disk','reset','doctor','run','demo','smoke','site','selftest','purity','test','loader')]
      [string] $Task = 'all')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
$tree = if ($env:LIN_SYSROOT) { $env:LIN_SYSROOT } else { '..\lin' }
$lin = if ($env:LIN_BIN) { $env:LIN_BIN } elseif (Test-Path "$tree\.lin\bin\lin.exe") {
    (Resolve-Path "$tree\.lin\bin\lin.exe").Path
} else { 'lin' }
if (Test-Path "$tree\core") { $env:LIN_SYSROOT = (Resolve-Path $tree).Path }
$rv = if ($env:RV32_DIR) { $env:RV32_DIR } else { '..\rv32' }
$scope = if ($env:SCOPE_DIR) { $env:SCOPE_DIR } else { '..\scope' }
$distro = if ($env:LINOS_WSL_DISTRO) { $env:LINOS_WSL_DISTRO } else { 'Ubuntu-24.04' }
$ovmf = if ($env:LINOS_OVMF_CODE) { $env:LINOS_OVMF_CODE } else { '/usr/share/OVMF/OVMF_CODE_4M.fd' }
$vars = if ($env:LINOS_OVMF_VARS) { $env:LINOS_OVMF_VARS } else { '/usr/share/OVMF/OVMF_VARS_4M.fd' }
$apps = 'build\desktop\APPS'
$boot = 'build\desktop\EFI\BOOT'
$tools = 'build\tools'
$disk = 'build\desktop.img'
$uiFont = if ($env:LINOS_UI_FONT) { $env:LINOS_UI_FONT } else { "$env:WINDIR\Fonts\segoeui.ttf" }
$font = $env:LINOS_CJK_FONT
if (!$font) {
    foreach ($name in 'Deng.ttf','simhei.ttf','STXIHEI.TTF','NotoSansSC-VF.ttf') {
        $path = Join-Path $env:WINDIR "Fonts\$name"
        if (Test-Path -LiteralPath $path) { $font = $path; break }
    }
}
if ($font -eq '-') { $font = $null }
function Invoke-LinBuild {
    & $lin @args
    if ($LASTEXITCODE -ne 0) { throw "Lin failed ($LASTEXITCODE) while running $args" }
}
function Build-Kernel {
    Invoke-LinBuild build --bare --target x86_64-uefi --soft-float kernel -o "$boot\BOOTX64.EFI"
}
function Build-Guest([string] $src, [string] $out, [string[]] $features) {
    $flags = @()
    foreach ($feature in $features) { $flags += @('-P', "pal_$feature=true") }
    Invoke-LinBuild build --target x86_64-custom --static @flags $src -o "$apps\$out"
}
function Build-DesktopArt {
    $cache = 'build\art'
    $null = New-Item -ItemType Directory -Force -Path $cache
    $bold = if ($env:LINOS_BOLD_FONT) { $env:LINOS_BOLD_FONT } else { "$env:WINDIR\Fonts\seguisb.ttf" }
    $mono = if ($env:LINOS_MONO_FONT) { $env:LINOS_MONO_FONT } else { "$env:WINDIR\Fonts\consola.ttf" }
    $cjk = if ($font) { $font } else { '-' }
    # The atlas only includes CJK characters actually used in shell and app labels.
    $chars = [Collections.Generic.SortedSet[char]]::new()
    Get-ChildItem kernel\wm,apps -Filter *.lin -Recurse -File | Where-Object {
        $_.FullName.Substring($PWD.Path.Length) -notmatch '\\(\.lin|build)\\' -and $_.Name -notlike '*_test.lin'
    } | ForEach-Object {
        $source = [IO.File]::ReadAllText($_.FullName)
        foreach ($hit in [regex]::Matches($source, '[\u3000-\u30FF\u3400-\u9FFF\uFF01-\uFF60]')) {
            $null = $chars.Add($hit.Value[0])
        }
    }
    [IO.File]::WriteAllText("$cache\labels.txt", ($chars -join ''), [Text.UTF8Encoding]::new($false))
    Invoke-LinBuild build tools\art -o "$tools\art.exe"
    & "$tools\art.exe" "$cache\ui.bin" $uiFont $bold $mono $cjk "$cache\labels.txt"
    if ($LASTEXITCODE -ne 0) { throw 'Cannot render desktop fonts.' }
    & "$tools\art.exe" landscape $cache
    if ($LASTEXITCODE -ne 0) { throw 'Cannot render desktop background.' }
}
function Build-User {
    Invoke-LinBuild build --bare --target x86_64-none --static --soft-float user\pal -o "$apps\PAL.A"
    Build-Guest apps\hello HELLO.A
    Build-Guest apps\fault_test FAULT.A
    Build-Guest apps\fs_test FS_TEST.A @('fs')
    Build-Guest apps\proc_test PROC_TEST.A @('fs','process')
    Build-Guest apps\thread_test THREAD_TEST.A @('threads')
    Build-Guest apps\net_test NET_TEST.A @('net')
    Build-Guest apps\studio STUDIO.A @('fs','process')
    Build-Guest apps\browser BROWSER.A @('fs','process','net')
    Build-Guest apps\fetch FETCH.A @('fs','process','net')
    Build-DesktopArt
    Invoke-LinBuild build tools\mkfat32 -o "$tools\mkfat32.exe"
}
function Build-Extras {
    if (Test-Path "$rv\lin.toml") { Build-Guest $rv RV32.A @('fs','process') }
    if (Test-Path "$scope\lin.toml") {
        Invoke-LinBuild build --bare --target riscv32-none --soft-float $scope -o "$apps\SCOPE.ELF"
    }
    if (Test-Path "$tree\compiler\lin.toml") {
        Build-Guest "$tree\compiler" LIN.A @('fs','process','threads')
    }
}
function Build-Disk {
    # Only the staging tree is disposable. Never mount or write a user's live image here.
    $stage = Join-Path (Resolve-Path build).Path ('stage-' + [Guid]::NewGuid().ToString('N'))
    $next = Join-Path $stage 'new.img'
    $root = Join-Path $stage 'root'
    $null = New-Item -Type Directory -Path $stage
    try {
        foreach ($dir in 'apps','fonts','work\hello_self\src','examples\hello_self\src') {
            $null = New-Item -ItemType Directory -Force -Path "$root\$dir"
        }
        if ($font) { Copy-Item -LiteralPath $font -Destination "$root\fonts\cjk.ttf" }
        else { Copy-Item -LiteralPath $uiFont -Destination "$root\fonts\latin.ttf" }
        foreach ($item in 'ui.bin','night.rgb','day.rgb') {
            Copy-Item -LiteralPath "build\art\$item" -Destination "$root\fonts\$item"
        }
        $artifacts = @('HELLO.A','FAULT.A','FS_TEST.A','PROC_TEST.A','THREAD_TEST.A','NET_TEST.A','BROWSER.A','FETCH.A','STUDIO.A')
        if (Test-Path "$rv\lin.toml") { $artifacts += 'RV32.A' }
        if (Test-Path "$scope\lin.toml") { $artifacts += 'SCOPE.ELF' }
        if (Test-Path "$tree\compiler\lin.toml") { $artifacts += 'LIN.A' }
        foreach ($name in $artifacts) {
            if (Test-Path "$apps\$name") {
                Copy-Item -LiteralPath "$apps\$name" -Destination (Join-Path "$root\apps" $name.ToLowerInvariant())
            }
        }
        if (Test-Path "$root\apps\lin.a") {
            $sys = (Resolve-Path $tree).Path
            foreach ($part in 'core','std','runtime') {
                Get-ChildItem -LiteralPath "$sys\$part" -Recurse -File | Where-Object {
                    ($_.Extension -eq '.lin' -or $_.Name -eq 'lin.toml') -and
                    $_.Name -notlike '*_test.lin' -and $_.FullName.Substring($sys.Length) -notmatch '\\(\.git|\.lin|build)\\'
                } | ForEach-Object {
                    $dest = Join-Path "$root\sysroot" $_.FullName.Substring($sys.Length + 1)
                    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest)
                    Copy-Item -LiteralPath $_.FullName -Destination $dest
                }
            }
        }
        foreach ($name in 'work','examples') {
            Copy-Item -LiteralPath 'examples\hello_self\lin.toml' -Destination "$root\$name\hello_self\lin.toml"
            Copy-Item -LiteralPath 'examples\hello_self\src\main.lin' -Destination "$root\$name\hello_self\src\main.lin"
        }
        Copy-Item -LiteralPath 'examples\hello_self\src\main.lin' -Destination "$root\work\hello_self.lin"
        Set-Content -LiteralPath "$root\readme.txt" -Encoding ASCII -Value 'Welcome to LinOS. Use the top bar or type help in Terminal. Your projects live in /work.'
        if (Test-Path site\index.html) {
            Copy-Item -LiteralPath site -Destination "$root\site" -Recurse
        }
        $previous = @()
        if ($Task -notin @('reset','demo','smoke')) {
            if (Test-Path -LiteralPath $disk) { $previous = @($disk) }
            elseif (Test-Path -LiteralPath 'build\disk.img') { $previous = @('build\disk.img') }
        }
        & "$tools\mkfat32.exe" $next 128 $root @previous
        if ($LASTEXITCODE -ne 0) { throw 'Failed to build disk. Original image left intact.' }
        if ($Task -in @('demo','smoke')) {
            $guest = "build/$(Split-Path -Leaf $stage)/new.img"
            $compiler = if (Test-Path "$root\apps\lin.a") { 'yes' } else { 'no' }
            & wsl.exe -d $distro --exec bash tools/qemu.sh $Task $ovmf $vars $guest $compiler
            if ($LASTEXITCODE -ne 0) { throw "QEMU $Task failed ($LASTEXITCODE)" }
            if ($Task -eq 'smoke') {
                $upgraded = Join-Path $stage 'upgraded.img'
                & "$tools\mkfat32.exe" $upgraded 128 $root $next
                if ($LASTEXITCODE -ne 0) { throw 'Failed to migrate guest test files.' }
                $guest = "build/$(Split-Path -Leaf $stage)/upgraded.img"
                & wsl.exe -d $distro --exec bash tools/qemu.sh smoke $ovmf $vars $guest $compiler reboot
                if ($LASTEXITCODE -ne 0) { throw "QEMU persistence check failed ($LASTEXITCODE)" }
            }
            return
        }
        if (Test-Path -LiteralPath $disk) {
            $target = (Resolve-Path -LiteralPath $disk).Path
            $backup = "$target.previous"
            if ($Task -eq 'reset') { $backup = "$target." + [DateTime]::Now.ToString('yyyyMMdd-HHmmss') + '.bak' }
            [IO.File]::Replace($next,$target,$backup)
            Write-Host "Previous desktop disk: $backup"
        } else { Move-Item -LiteralPath $next -Destination $disk }
    } finally {
        $stagingParent = (Resolve-Path build).Path
        $actual = (Resolve-Path -LiteralPath $stage).Path
        if ((Split-Path -Parent $actual) -eq $stagingParent -and (Split-Path -Leaf $actual) -match '^stage-[0-9a-f]{32}$') {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
if ($Task -eq 'site') {
    & wsl.exe -d $distro --exec bash tools/check-site.sh
    exit $LASTEXITCODE
}
if ($Task -in @('doctor','selftest','run','purity')) {
    if ($Task -eq 'doctor') {
        Write-Host "Lin binary: $lin"
        Invoke-LinBuild --version
        Write-Host "Lin compiler sources: $(Test-Path "$tree\compiler\lin.toml")"
        Write-Host "RV32 / Scope: $(Test-Path "$rv\lin.toml") / $(Test-Path "$scope\lin.toml")"
        Write-Host "CJK font: $font"
    }
    & wsl.exe -d $distro --exec bash tools/qemu.sh $Task $ovmf $vars
    exit $LASTEXITCODE
}
if ($Task -in @('test','loader')) {
    Invoke-LinBuild test kernel\loader
    if ($Task -eq 'test') {
        foreach ($module in 'kernel\fs','tools\mkfat32','kernel\net','apps\studio','apps\browser') { Invoke-LinBuild test $module }
    }
    exit 0
}
$null = New-Item -ItemType Directory -Force -Path $apps,$boot,$tools
if ($Task -eq 'art') { Build-DesktopArt }
if ($Task -in @('all','user')) { Build-User }
if ($Task -in @('all','extras')) { Build-Extras }
if ($Task -in @('all','kernel')) { Build-Kernel }
if ($Task -in @('all','disk','reset','smoke','demo')) { Build-Disk }

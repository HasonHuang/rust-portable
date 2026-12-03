[CmdletBinding()]
param(
    [string]$Version = '',
    [string]$Revision = '',
    [string]$OutputDir = '',
    [switch]$SkipDoctor,
    [switch]$SkipSpaceCheck,
    [switch]$KeepStaging
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Write-Step {
    param([string]$Message)
    Write-Host ''
    Write-Host "[build] $Message"
}

function Copy-Tree {
    param(
        [string]$Source,
        [string]$Destination,
        [string[]]$ExcludeDirs = @()
    )

    if (-not (Test-Path -LiteralPath $Destination)) {
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    }

    $roboArgs = @(
        $Source,
        $Destination,
        '/E',
        '/MT:8',
        '/R:1',
        '/W:1',
        '/NFL',
        '/NDL',
        '/NJH',
        '/NJS',
        '/NP'
    )
    if ($ExcludeDirs.Count -gt 0) {
        $roboArgs += '/XD'
        $roboArgs += $ExcludeDirs
    }

    & robocopy @roboArgs | Out-Null
    if ($LASTEXITCODE -ge 8) {
        throw "robocopy failed with exit code $LASTEXITCODE while copying $Source"
    }
    $global:LASTEXITCODE = 0
}

function Get-ToolVersion {
    param(
        [string]$Path,
        [string[]]$ToolArgs = @()
    )

    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $Path @ToolArgs 2>$null
        if ($LASTEXITCODE -ne 0 -or $null -eq $output) {
            return 'unavailable'
        }
        return ([string]($output | Select-Object -First 1)).Trim()
    }
    catch {
        return 'unavailable'
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }
}

function Get-ShortPathName {
    param([string]$Path)

    if (-not ('RustPortable.NativeMethods' -as [type])) {
        Add-Type -Namespace RustPortable -Name NativeMethods -MemberDefinition @'
[DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern uint GetShortPathNameW(string lpszLongPath, System.Text.StringBuilder lpszShortPath, uint cchBuffer);
'@
    }

    $buffer = New-Object -TypeName System.Text.StringBuilder -ArgumentList 260
    $length = [RustPortable.NativeMethods]::GetShortPathNameW($Path, $buffer, $buffer.Capacity)
    if ($length -gt $buffer.Capacity) {
        $buffer = New-Object -TypeName System.Text.StringBuilder -ArgumentList ([int]$length + 1)
        $length = [RustPortable.NativeMethods]::GetShortPathNameW($Path, $buffer, $buffer.Capacity)
    }
    if ($length -gt 0) { return $buffer.ToString() }
    return $Path
}

function Invoke-CmdScript {
    param(
        [string]$ScriptPath,
        [string[]]$ScriptArguments = @()
    )

    $cmd = Join-Path $env:SystemRoot 'System32\cmd.exe'
    $argument = '""' + $ScriptPath + '""'
    if ($ScriptArguments.Count -gt 0) {
        $argument = $argument + ' ' + ($ScriptArguments -join ' ')
    }
    $process = Start-Process -FilePath $cmd -ArgumentList @('/d', '/c', $argument) -NoNewWindow -Wait -PassThru
    return $process.ExitCode
}

function Test-WindowsSpacePath {
    param([string]$PackageRoot)

    $spacePackage = Join-Path $env:ProgramFiles 'rp-space'
    $checkScript = Join-Path $spacePackage 'check.cmd'

    Remove-Item -LiteralPath $spacePackage -Recurse -Force -ErrorAction SilentlyContinue
    try {
        New-Item -ItemType Directory -Path $spacePackage -Force | Out-Null
    }
    catch {
        throw "Cannot create the space-path self-check directory '$spacePackage'. Run from an elevated shell or pass -SkipSpaceCheck. $($_.Exception.Message)"
    }

    try {
        Copy-Tree -Source $PackageRoot -Destination $spacePackage

        $shortWindows = Get-ShortPathName (Join-Path $spacePackage 'windows')
        if ($shortWindows -match ' ') {
            throw "The space-path self-check needs Windows 8.3 short names, but the short path still contains spaces: $shortWindows"
        }

        $lines = @(
            '@echo off',
            'setlocal',
            'call "%~dp0windows\env.bat"',
            'if errorlevel 1 exit /b 1',
            '',
            'if not "%CARGO_HOME%"=="%CARGO_HOME: =%" goto :space_error',
            'if not "%RUSTUP_HOME%"=="%RUSTUP_HOME: =%" goto :space_error',
            'if not "%MINGW_HOME%"=="%MINGW_HOME: =%" goto :space_error',
            '',
            'echo [check] CARGO_HOME = %CARGO_HOME%',
            'echo [check] RUSTUP_HOME = %RUSTUP_HOME%',
            'echo [check] MINGW_HOME = %MINGW_HOME%',
            '',
            'where rustc',
            '',
            'rustc --version || exit /b 1',
            'cargo --version || exit /b 1',
            'gcc --version || exit /b 1',
            '',
            'cargo build --manifest-path "%~dp0shared\examples\hello\Cargo.toml" --target-dir "%~dp0target-check"',
            'if errorlevel 1 exit /b 1',
            '',
            '"%~dp0target-check\debug\hello.exe" > "%~dp0hello.out"',
            'if errorlevel 1 exit /b 1',
            'findstr /c:"Hello from the portable Rust environment" "%~dp0hello.out" >nul',
            'if errorlevel 1 exit /b 1',
            '',
            'call "%~dp0windows\doctor.bat" --no-pause',
            'if errorlevel 1 exit /b 1',
            'exit /b 0',
            '',
            ':space_error',
            'echo [check] ERROR: an environment variable still contains spaces.',
            'exit /b 1'
        )
        [System.IO.File]::WriteAllLines($checkScript, $lines, (New-Object System.Text.ASCIIEncoding))

        $exitCode = Invoke-CmdScript -ScriptPath $checkScript
        if ($exitCode -ne 0) {
            throw "The space-path self-check failed with exit code $exitCode"
        }

        $configure = Join-Path $spacePackage 'windows\configure-env.bat'
        $remove = Join-Path $spacePackage 'windows\remove-env.bat'
        try {
            $exitCode = Invoke-CmdScript -ScriptPath $configure -ScriptArguments @('--no-pause')
            if ($exitCode -ne 0) {
                throw "configure-env.bat failed with exit code $exitCode"
            }
            foreach ($name in @('CARGO_HOME', 'RUSTUP_HOME', 'MINGW_HOME')) {
                $value = [string](Get-ItemPropertyValue -Path 'HKCU:\Environment' -Name $name -ErrorAction SilentlyContinue)
                if ([string]::IsNullOrWhiteSpace($value)) {
                    throw "configure-env.bat did not write $name"
                }
                if ($value -match ' ') {
                    throw "configure-env.bat wrote spaces in ${name}: $value"
                }
            }
        }
        finally {
            $exitCode = Invoke-CmdScript -ScriptPath $remove -ScriptArguments @('--no-pause')
            if ($exitCode -ne 0) {
                Write-Warning "remove-env.bat failed with exit code $exitCode"
            }
        }
    }
    finally {
        Remove-Item -LiteralPath $spacePackage -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$repoRoot = Split-Path -Parent $PSScriptRoot

if ([string]::IsNullOrWhiteSpace($Version)) {
    throw "Version is required. Pass the Rust version from the release tag."
}
if ($Version -notmatch '^\d+\.\d+\.\d+$') {
    throw "Invalid Rust version '$Version'. Use MAJOR.MINOR.PATCH."
}
if ([string]::IsNullOrWhiteSpace($Revision)) {
    $Revision = ''
} elseif ($Revision -notmatch '^r[0-9]+$') {
    throw "Invalid revision '$Revision'. Use r<N>, for example r1."
}

$rustVersion = $Version
$releaseVersion = $Version
if ($Revision) {
    $releaseVersion = "$Version-$Revision"
}
$assetVersion = $releaseVersion
$bundleRevision = 'none'
if ($Revision) {
    $bundleRevision = $Revision
}

if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $OutputDir = Join-Path $repoRoot 'dist'
}
$OutputDir = [System.IO.Path]::GetFullPath($OutputDir)

$platform = 'windows-x64'
$assetName = "rust-portable-v$assetVersion-$platform.zip"
$zipPath = Join-Path $OutputDir $assetName
$sumPath = Join-Path $OutputDir 'SHA256SUMS'
$stageRoot = Join-Path $OutputDir '_stage'
$packageRoot = Join-Path $stageRoot 'rust-portable'

$windowsSrc = Join-Path $repoRoot 'windows'
$sharedSrc = Join-Path $repoRoot 'shared'

$required = @(
    (Join-Path $windowsSrc 'cargo\bin\rustc.exe'),
    (Join-Path $windowsSrc 'cargo\bin\cargo.exe'),
    (Join-Path $windowsSrc 'cargo\bin\rustup.exe'),
    (Join-Path $windowsSrc 'toolchain\mingw64\bin\gcc.exe'),
    (Join-Path $windowsSrc 'configure-env.bat'),
    (Join-Path $windowsSrc 'remove-env.bat'),
    (Join-Path $windowsSrc 'doctor.bat'),
    (Join-Path $windowsSrc 'scripts\env-core.bat'),
    (Join-Path $sharedSrc 'examples\hello\Cargo.toml'),
    (Join-Path $sharedSrc 'tests\smoke.c')
)
foreach ($file in $required) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw "The build inputs are incomplete. Missing: $file"
    }
}

# CI installs a versioned toolchain such as 1.100.0-x86_64-pc-windows-gnu,
# while a local environment may use the stable-* channel alias.
$toolchainRoot = Join-Path $windowsSrc 'rustup\toolchains'
$toolchainRustc = @(
    Get-ChildItem -LiteralPath $toolchainRoot -Directory -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'bin\rustc.exe' } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
)
if ($toolchainRustc.Count -eq 0) {
    throw "No Rust toolchain found under $toolchainRoot. Run scripts\prepare-windows.ps1 first."
}

Write-Step "Preparing staging directory for v$releaseVersion"
if (Test-Path -LiteralPath $stageRoot) {
    Remove-Item -LiteralPath $stageRoot -Recurse -Force
}
New-Item -ItemType Directory -Path $packageRoot -Force | Out-Null
if (-not (Test-Path -LiteralPath $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

Write-Step 'Copying Windows toolchain and scripts'
Copy-Tree -Source $windowsSrc -Destination (Join-Path $packageRoot 'windows') -ExcludeDirs @(
    (Join-Path $windowsSrc 'cargo\registry'),
    (Join-Path $windowsSrc 'cargo\git'),
    (Join-Path $windowsSrc 'cargo\.package-cache'),
    (Join-Path $windowsSrc 'rustup\downloads'),
    (Join-Path $windowsSrc 'rustup\tmp')
)

# rustup creates proxies for tools whose components are not bundled. Each proxy
# is a full copy of rustup.exe, so drop the unused ones to keep the ZIP smaller.
$unusedProxies = @('rls.exe', 'rust-gdbgui.exe', 'rust-lldb.exe', 'cargo-miri.exe')
foreach ($proxy in $unusedProxies) {
    $proxyPath = Join-Path $packageRoot "windows\cargo\bin\$proxy"
    if (Test-Path -LiteralPath $proxyPath) {
        Remove-Item -LiteralPath $proxyPath -Force
    }
}

Write-Step 'Copying shared files'
Copy-Tree -Source $sharedSrc -Destination (Join-Path $packageRoot 'shared')

foreach ($name in @('README.md', 'LICENSE', 'CHANGELOG.md')) {
    $source = Join-Path $repoRoot $name
    if (Test-Path -LiteralPath $source -PathType Leaf) {
        Copy-Item -LiteralPath $source -Destination $packageRoot
    }
}

# Write the release metadata from the release tag. VERSION stays for compatibility
# with older installers; RUST_VERSION and RELEASE_VERSION are the current names.
$utf8 = New-Object System.Text.UTF8Encoding($false)
$stagedVersionPath = Join-Path $packageRoot 'VERSION'
[System.IO.File]::WriteAllText($stagedVersionPath, "$rustVersion`n", $utf8)
$stagedRustVersionPath = Join-Path $packageRoot 'RUST_VERSION'
[System.IO.File]::WriteAllText($stagedRustVersionPath, "$rustVersion`n", $utf8)
$stagedReleaseVersionPath = Join-Path $packageRoot 'RELEASE_VERSION'
[System.IO.File]::WriteAllText($stagedReleaseVersionPath, "$releaseVersion`n", $utf8)

$cargoHome = Join-Path $packageRoot 'windows\cargo'
$rustupHome = Join-Path $packageRoot 'windows\rustup'
$mingwHome = Join-Path $packageRoot 'windows\toolchain\mingw64'
$cargoBin = Join-Path $cargoHome 'bin'
$mingwBin = Join-Path $mingwHome 'bin'

$env:CARGO_HOME = $cargoHome
$env:RUSTUP_HOME = $rustupHome
$env:MINGW_HOME = $mingwHome
$env:RUST_PORTABLE_HOME = $packageRoot
$env:RUST_PORTABLE_WINDOWS_DIR = (Join-Path $packageRoot 'windows')
$env:RUST_PORTABLE_SHARED = (Join-Path $packageRoot 'shared')
$env:PATH = "$cargoBin;$mingwBin;$env:PATH"

$rustcVersion = Get-ToolVersion -Path (Join-Path $cargoBin 'rustc.exe') -ToolArgs @('--version')
$cargoVersion = Get-ToolVersion -Path (Join-Path $cargoBin 'cargo.exe') -ToolArgs @('--version')
$rustupVersion = Get-ToolVersion -Path (Join-Path $cargoBin 'rustup.exe') -ToolArgs @('--version')
$gccVersion = Get-ToolVersion -Path (Join-Path $mingwBin 'gcc.exe') -ToolArgs @('--version')

if ($rustcVersion -notmatch '^rustc (\d+\.\d+\.\d+)') {
    throw "Cannot determine the Rust version from '$rustcVersion'. Run scripts\prepare-windows.ps1 first."
}
$rustcSemver = $Matches[1]
if ($rustcSemver -ne $rustVersion) {
    throw "The toolchain reports Rust $rustcSemver, but RUST_VERSION is $rustVersion."
}

$gitCommit = 'unknown'
try {
    $gitCommit = (& git -C $repoRoot rev-parse --short HEAD 2>$null)
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($gitCommit)) {
        $gitCommit = 'unknown'
    }
}
catch {
    $gitCommit = 'unknown'
}

$builtAt = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
$buildInfo = @"
rust-portable $assetVersion
Platform: $platform
Rust version: $rustVersion
Release version: $releaseVersion
Bundle revision: $bundleRevision
Built (UTC): $builtAt
Git commit: $gitCommit
Rust target: x86_64-pc-windows-gnu

$rustcVersion
$cargoVersion
$rustupVersion
$gccVersion
"@
$buildInfoPath = Join-Path $packageRoot 'BUILD-INFO.txt'
[System.IO.File]::WriteAllText($buildInfoPath, $buildInfo + "`r`n", (New-Object System.Text.UTF8Encoding($false)))

if (-not $SkipDoctor) {
    Write-Step 'Running the staged environment self-check'
    $doctor = Join-Path $packageRoot 'windows\doctor.bat'
    & $doctor '--no-pause'
    if ($LASTEXITCODE -ne 0) {
        throw "doctor.bat failed with exit code $LASTEXITCODE"
    }
}

if (-not $SkipSpaceCheck) {
    Write-Step 'Checking a package path with spaces'
    Test-WindowsSpacePath -PackageRoot $packageRoot
}

Write-Step 'Creating the ZIP archive'
if (Test-Path -LiteralPath $zipPath) {
    Remove-Item -LiteralPath $zipPath -Force
}

$sevenZip = Join-Path $env:ProgramFiles '7-Zip\7z.exe'
if (-not (Test-Path -LiteralPath $sevenZip)) {
    $sevenZip = $null
    if (${env:ProgramFiles(x86)}) {
        $candidate = Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe'
        if (Test-Path -LiteralPath $candidate) { $sevenZip = $candidate }
    }
}
if (-not $sevenZip) {
    $sevenZipCommand = Get-Command '7z.exe' -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($sevenZipCommand) {
        $sevenZip = $sevenZipCommand.Source
    }
}

if ($sevenZip) {
    Write-Host "[build] Using 7-Zip with maximum compression: $sevenZip"
    Push-Location $stageRoot
    try {
        & $sevenZip a -tzip -mx=9 -mmt=on -bso0 -bsp0 $zipPath 'rust-portable'
        if ($LASTEXITCODE -ge 2) {
            throw "7-Zip failed with exit code $LASTEXITCODE"
        }
    }
    finally {
        Pop-Location
    }
}
else {
    $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
    if (-not (Test-Path -LiteralPath $tar)) {
        throw 'No archive tool found. Install 7-Zip or use Windows 10/11 tar.exe.'
    }
    Write-Host '[build] 7-Zip not found; falling back to tar.exe with default compression.'
    & $tar -a -c -f $zipPath -C $stageRoot 'rust-portable'
    if ($LASTEXITCODE -ne 0) {
        throw "tar.exe failed with exit code $LASTEXITCODE"
    }
}

Write-Step 'Writing SHA256 checksum'
$hash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
$checksumText = "$hash  $assetName`n"
[System.IO.File]::WriteAllText($sumPath, $checksumText, (New-Object System.Text.UTF8Encoding($false)))

$size = (Get-Item -LiteralPath $zipPath).Length
$sizeMiB = [math]::Round($size / 1MB, 1)

if (-not $KeepStaging) {
    Remove-Item -LiteralPath $stageRoot -Recurse -Force
}

Write-Host ''
Write-Host '[build] Windows package created.'
Write-Host "  Release : $releaseVersion"
Write-Host "  Rust    : $rustVersion"
if ($revision) {
    Write-Host "  Revision: $revision"
}
Write-Host "  Asset   : $zipPath"
Write-Host "  Size    : $sizeMiB MiB"
Write-Host "  SHA256  : $hash"
Write-Host "  Sums    : $sumPath"
Write-Host ''

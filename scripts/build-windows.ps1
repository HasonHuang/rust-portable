[CmdletBinding()]
param(
    [string]$OutputDir = '',
    [switch]$SkipDoctor,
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

$repoRoot = Split-Path -Parent $PSScriptRoot

function Read-VersionFile {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Missing version file: $Path"
    }

    $known = @('RUST_VERSION', 'RELEASE_VERSION')
    $values = @{}
    foreach ($line in Get-Content -LiteralPath $Path) {
        $text = ([string]$line).Trim()
        if ([string]::IsNullOrEmpty($text) -or $text.StartsWith('#')) {
            continue
        }
        $separator = $text.IndexOf('=')
        if ($separator -le 0) {
            throw "Invalid line in ${Path}: $line"
        }
        $key = $text.Substring(0, $separator).Trim()
        $value = $text.Substring($separator + 1).Trim()
        if ($known -notcontains $key) {
            throw "Unknown key '$key' in $Path. Use RUST_VERSION or RELEASE_VERSION."
        }
        if ($values.ContainsKey($key)) {
            throw "Duplicate key '$key' in $Path"
        }
        $values[$key] = $value
    }

    foreach ($key in $known) {
        if (-not $values.ContainsKey($key)) {
            throw "Missing $key in $Path"
        }
    }
    return $values
}

$versions = Read-VersionFile -Path (Join-Path $repoRoot 'versions.env')
$rustVersion = [string]$versions['RUST_VERSION']
$releaseVersion = [string]$versions['RELEASE_VERSION']

if ($rustVersion -notmatch '^\d+\.\d+\.\d+$') {
    throw "Invalid RUST_VERSION '$rustVersion'. Use MAJOR.MINOR.PATCH."
}
if ($releaseVersion -match '^(\d+\.\d+\.\d+)(-r[0-9]+)?$') {
    $releaseCore = $Matches[1]
} else {
    throw "Invalid RELEASE_VERSION '$releaseVersion'. Use MAJOR.MINOR.PATCH or MAJOR.MINOR.PATCH-rN."
}
if ($releaseCore -ne $rustVersion) {
    throw "RELEASE_VERSION '$releaseVersion' must start with RUST_VERSION '$rustVersion'."
}

$revision = ''
if ($releaseVersion -match '-r([0-9]+)$') {
    $revision = "r$($Matches[1])"
}

$assetVersion = $releaseVersion
$bundleRevision = 'none'
if ($revision) {
    $bundleRevision = $revision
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

# Write the release metadata from versions.env. VERSION stays for compatibility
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

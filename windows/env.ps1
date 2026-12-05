# Activate the portable Rust environment for Windows in the CURRENT PowerShell session.
# Usage (dot-source it):  . .\windows\env.ps1
# Or from any directory: . "D:\rust-portable\windows\env.ps1"

function Get-PortableShortPath {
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

$windowsDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($windowsDir)) {
    throw "env.ps1 must be run from a file (do not paste its contents)."
}

$packageRoot = Split-Path -Parent $windowsDir

# Prefer the Windows 8.3 short path. WinLibs GCC still uses its long
# installation path for optional files, so a path without spaces is safest.
$toolchainWindowsDir = $windowsDir
if (-not $env:RUST_PORTABLE_DISABLE_SHORT_PATH -and $windowsDir -match ' ') {
    $toolchainWindowsDir = Get-PortableShortPath $windowsDir
    if ($toolchainWindowsDir -match ' ') {
        Write-Warning "The package path contains spaces, and Windows 8.3 short paths are not available. The toolchain uses the normal path. Use a path without spaces, for example D:\rust-portable."
        $toolchainWindowsDir = $windowsDir
    }
}

$cargoHome = Join-Path $toolchainWindowsDir 'cargo'
$rustupHome = Join-Path $toolchainWindowsDir 'rustup'
$mingwHome = Join-Path $toolchainWindowsDir 'toolchain\mingw64'
$cargoBin = Join-Path $cargoHome 'bin'
$mingwBin = Join-Path $mingwHome 'bin'
$sharedDir = Join-Path $packageRoot 'shared'

$required = @(
    (Join-Path $cargoBin 'rustc.exe'),
    (Join-Path $cargoBin 'cargo.exe'),
    (Join-Path $mingwBin 'gcc.exe')
)
foreach ($item in $required) {
    if (-not (Test-Path -LiteralPath $item -PathType Leaf)) {
        throw "Portable environment is incomplete. Missing: $item"
    }
}

# CI installs a versioned toolchain such as 1.100.0-x86_64-pc-windows-gnu,
# while a local environment may use the stable-* channel alias.
$toolchainRoot = Join-Path $rustupHome 'toolchains'
$toolchainRustc = @(
    Get-ChildItem -LiteralPath $toolchainRoot -Directory -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'bin\rustc.exe' } |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }
)
if ($toolchainRustc.Count -eq 0) {
    throw "Portable environment is incomplete. No Rust toolchain under: $toolchainRoot"
}

$env:RUST_PORTABLE_HOME = $packageRoot
$env:RUST_PORTABLE_WINDOWS_DIR = $windowsDir
$env:RUST_PORTABLE_SHARED = $sharedDir
$env:CARGO_HOME = $cargoHome
$env:RUSTUP_HOME = $rustupHome
$env:MINGW_HOME = $mingwHome
$env:RUST_PORTABLE_ENV = $windowsDir

$keep = foreach ($entry in ($env:Path -split ';')) {
    $value = $entry.Trim()
    if ([string]::IsNullOrWhiteSpace($value)) { continue }
    if ($value.TrimEnd('\') -ieq $cargoBin.TrimEnd('\')) { continue }
    if ($value.TrimEnd('\') -ieq $mingwBin.TrimEnd('\')) { continue }
    $value
}
$env:Path = (@($cargoBin, $mingwBin) + @($keep)) -join ';'

Write-Host "[rust-portable] Windows environment activated: $packageRoot"

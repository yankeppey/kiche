<#
.SYNOPSIS
  Build libquiche.{lib,dll,dll.lib} for Windows via cargo (MSVC + NASM).

.PARAMETER Arch
  Target architecture. Only x86_64 is supported for now.

.OUTPUTS
  build/quiche/windows/<arch>/quiche.dll          (no `lib` prefix — cargo/MSVC convention)
  build/quiche/windows/<arch>/quiche.dll.lib      (import library)
  build/quiche/windows/<arch>/quiche.lib          (static library, optional)
  build/quiche/windows/<arch>/include/quiche.h
  Flat layout — matches LIBQUICHE_JVM_NATIVE_ROOT convention used by
  build_quiche_jni_windows.ps1.
#>
param(
  [string]$Arch = "x86_64"
)

$ErrorActionPreference = "Stop"

$ScriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = (Resolve-Path (Join-Path $ScriptDir "..")).Path
$QuicheDir   = Join-Path $ProjectRoot "third_party/quiche"

if ($Arch -ne "x86_64") { throw "Unsupported arch: $Arch (only x86_64 is supported)" }
$RustTarget = "x86_64-pc-windows-msvc"

$OutDir = Join-Path $ProjectRoot "build/quiche/windows/$Arch"

# No CARGO_PROFILE_RELEASE_* override: MSVC keeps debug info in a separate .pdb, so the .dll is
# already small (3.2 MB in 0.28.0-1). See build_quiche_apple.sh for why the override is avoided.

Write-Host "Building libquiche for $RustTarget ..."
cargo build --manifest-path "$QuicheDir/quiche/Cargo.toml" --target $RustTarget --features ffi --release
if ($LASTEXITCODE -ne 0) { throw "cargo build failed" }

New-Item -ItemType Directory -Force -Path $OutDir, (Join-Path $OutDir "include") | Out-Null

# cargo's cdylib output on Windows MSVC: `quiche.dll` + `quiche.dll.lib`
# (no `lib` prefix — that's a Unix convention rustc only applies on non-Windows
# targets). The staticlib output is the separate `quiche.lib`.
$cargoRelease = Join-Path $QuicheDir "target/$RustTarget/release"
Copy-Item (Join-Path $cargoRelease "quiche.lib")     $OutDir -Force
Copy-Item (Join-Path $cargoRelease "quiche.dll")     $OutDir -Force
Copy-Item (Join-Path $cargoRelease "quiche.dll.lib") $OutDir -Force
Copy-Item (Join-Path $QuicheDir "quiche/include/quiche.h") (Join-Path $OutDir "include") -Force

Write-Host "Built quiche.{lib,dll,dll.lib} -> $OutDir/"

# Windows VC++ runtime staging library.
#
# Dot-sourced by the packaging/installer build scripts and by the CI
# verification workflow. Splitting the constants and functions out of the CLI
# wrapper keeps the pinned SHA256 and the DLL list in exactly one place.
#
# Keep this file free of a `param()` block and of any top-level side effects so
# it can be dot-sourced safely.

$ErrorActionPreference = 'Stop'

# The 2015-2022 x64 redistributable is served from this rolling "latest 17.x"
# URL. The SHA256 is pinned so a silent republish by Microsoft fails the build
# instead of shipping an unexpected payload; bump the pin deliberately when the
# redistributable is intentionally updated.
$script:VCRedistUrl    = 'https://aka.ms/vs/17/release/vc_redist.x64.exe'
$script:VCRedistSha256 = 'cc0ff0eb1dc3f5188ae6300faef32bf5beeba4bdd6e8e445a9184072096b713b'

# The DLLs a release `flutter build windows` links against that are NOT part of
# the OS (unlike ucrtbase.dll): they come from the VC++ redistributable and are
# precisely what is missing on a clean machine without it (issue #1493).
function Get-VCRuntimeDllNames {
  return @('msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll', 'concrt140.dll')
}

<#
.SYNOPSIS
Download VC_redist.x64.exe and verify its pinned SHA256.

Returns the absolute path to the verified file. Already-staged files with a
matching hash are reused; a mismatched file is re-downloaded.
#>
function Get-VCRedistInstaller {
  param([Parameter(Mandatory = $true)][string]$RedistDir)

  $dest = Join-Path $RedistDir 'VC_redist.x64.exe'
  New-Item -ItemType Directory -Force -Path $RedistDir | Out-Null

  if (Test-Path -LiteralPath $dest) {
    $existing = (Get-FileHash -Algorithm SHA256 -LiteralPath $dest).Hash.ToLowerInvariant()
    if ($existing -eq $script:VCRedistSha256) {
      Write-Host "VC_redist.x64.exe already staged with a matching SHA256 ($existing)."
      return $dest
    }
    Write-Host "Staged VC_redist.x64.exe hash mismatch ($existing); re-downloading."
    Remove-Item -LiteralPath $dest -Force
  }

  $tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("VC_redist.x64." + [guid]::NewGuid().ToString('N') + '.download')
  try {
    Invoke-WebRequest -Uri $script:VCRedistUrl -OutFile $tmp -UseBasicParsing
    $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $tmp).Hash.ToLowerInvariant()
    if ($hash -ne $script:VCRedistSha256) {
      throw ("VC_redist.x64.exe SHA256 mismatch: expected {0}, got {1}" -f $script:VCRedistSha256, $hash)
    }
    Move-Item -LiteralPath $tmp -Destination $dest -Force
    Write-Host "VC_redist.x64.exe downloaded and verified (SHA256 $hash)."
  }
  finally {
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
  }
  return $dest
}

<#
.SYNOPSIS
Copy the VC++ runtime DLLs next to the app executable so the portable bundle is
self-contained. Fails loudly if any DLL is missing from the build machine or
cannot be staged, so a zip that cannot start is never produced.
#>
function Stage-VCRuntimeDlls {
  param([Parameter(Mandatory = $true)][string]$RuntimeDir)

  if (-not (Test-Path -LiteralPath $RuntimeDir)) {
    throw "Windows release directory not found: $RuntimeDir — run the Flutter build first."
  }

  $sysDir = Join-Path $env:SystemRoot 'System32'
  foreach ($name in (Get-VCRuntimeDllNames)) {
    $src = Join-Path $sysDir $name
    if (-not (Test-Path -LiteralPath $src)) {
      throw ("Required VC++ runtime DLL missing from the build machine: $src. Refusing to ship a non-self-contained portable build.")
    }
    Copy-Item -LiteralPath $src -Destination (Join-Path $RuntimeDir $name) -Force
  }

  foreach ($name in (Get-VCRuntimeDllNames)) {
    if (-not (Test-Path -LiteralPath (Join-Path $RuntimeDir $name))) {
      throw "Failed to stage $name next to the app executable."
    }
  }
  Write-Host "Staged VC++ runtime DLLs next to the executable: $((Get-VCRuntimeDllNames) -join ', ')"
}

<#
.SYNOPSIS
PowerShell port of the Inno `NeedsVCRedist` detection, parameterised so CI can
prove the logic without touching the machine's real system directory or
registry. Returns $true when the runtime is missing (needs install): the
runtime counts as installed when EITHER the registry flag is set OR the two
runtime DLLs are present in $SysDir.
#>
function Test-VCRedistNeeded {
  param(
    [Parameter(Mandatory = $true)][string]$SysDir,
    [Parameter(Mandatory = $true)][bool]$RegistryInstalled
  )
  $dllsPresent = (Test-Path -LiteralPath (Join-Path $SysDir 'msvcp140.dll')) -and
                 (Test-Path -LiteralPath (Join-Path $SysDir 'vcruntime140.dll'))
  return (-not ($RegistryInstalled -or $dllsPresent))
}
